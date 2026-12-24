package com.n2nbox.n2n_flutter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor

class N2nVpnService : VpnService() {
    companion object {
        const val ACTION_START = "com.n2nbox.n2n_flutter.START"
        const val ACTION_STOP = "com.n2nbox.n2n_flutter.STOP"
        const val EXTRA_PROFILE = "profile_map"

        private const val CHANNEL_ID = "n2nbox_vpn_channel"
        private const val NOTIFICATION_ID = 1001

        @Volatile
        var isRunning: Boolean = false

        @Volatile
        var activeSupernode: String = ""

        @Volatile
        var eventListener: ((Map<String, Any?>) -> Unit)? = null

        @Volatile
        private var instance: N2nVpnService? = null

        fun stop(context: Context) {
            val intent = Intent(context, N2nVpnService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }

        fun requestRefreshPeers() {
            instance?.queryPeersNow()
        }

        fun setForeground(isForeground: Boolean) {
            instance?.updateForegroundMode(isForeground)
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var tunInterface: ParcelFileDescriptor? = null
    private var isForegroundUi: Boolean = true
    private var activeVersion: String = "v26"

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!isRunning || !isForegroundUi) {
                return
            }
            queryStatsNow()
            queryPeersNow()
            handler.postDelayed(this, 1000L)
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
    }

    override fun onDestroy() {
        stopTunnel()
        instance = null
        super.onDestroy()
    }

    @Suppress("UNCHECKED_CAST")
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_STOP) {
            stopTunnel()
            stopSelf()
            return START_NOT_STICKY
        }

        if (intent.action == ACTION_START) {
            val profile = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getSerializableExtra(EXTRA_PROFILE, HashMap::class.java) as? HashMap<String, Any?>
            } else {
                @Suppress("DEPRECATION")
                intent.getSerializableExtra(EXTRA_PROFILE) as? HashMap<String, Any?>
            }
            if (profile != null) {
                startTunnel(profile)
            }
        }
        return START_STICKY
    }

    override fun onRevoke() {
        emitLog(1, "[VpnService] 系统已收回 VPN 权限，正在停止隧道")
        stopTunnel()
        stopSelf()
        super.onRevoke()
    }

    private fun startTunnel(profile: Map<String, Any?>) {
        stopTunnel()

        val name = (profile["name"] as? String).orEmpty().ifBlank { "默认配置" }
        val version = if (profile["version"] == "v2") "v2" else "v26"
        val supernode = (profile["supernode"] as? String).orEmpty()
        val ipv4Raw = (profile["ipv4"] as? String).orEmpty().trim()
        val netmask = (profile["netmask"] as? String).orEmpty().ifBlank { "255.255.255.0" }
        val ipv6Raw = (profile["ipv6"] as? String).orEmpty().trim()
        val gw4 = (profile["defaultGateway"] as? String).orEmpty().trim()
        val dnsRaw = (profile["dnsServer"] as? String).orEmpty().trim()
        val mtu = ((profile["mtu"] as? Number)?.toInt() ?: 1290).coerceAtLeast(1200)
        val enableDefaultRoute = (profile["enableDefaultRoute"] as? Boolean) ?: false
        val customRoutes = (profile["customRoutes"] as? String).orEmpty()

        activeVersion = version
        activeSupernode = supernode

        startForeground(NOTIFICATION_ID, buildNotification("n2nbox · $name", "正在启动 $version 隧道..."))
        emitState("connecting", "正在创建 Android VPN 网卡...")

        try {
            val builder = Builder()
                .setSession("n2nbox-$name")
                .setMtu(mtu)

            // IPv4 地址
            val prefix4 = netmaskToPrefix(netmask)
            val v4Addr = if (ipv4Raw.isNotEmpty() && ipv4Raw != "dhcp") {
                ipv4Raw.substringBefore("/")
            } else {
                "192.168.254.10"
            }
            builder.addAddress(v4Addr, prefix4)

            // IPv6 地址（仅 v26）
            if (version == "v26" && ipv6Raw.contains("/")) {
                val seg = ipv6Raw.split("/")
                val p6 = seg[1].toIntOrNull()
                if (seg[0].isNotBlank() && p6 != null && p6 in 0..128) {
                    builder.addAddress(seg[0].trim(), p6)
                }
            }

            // 路由配置
            if (enableDefaultRoute && gw4.isNotEmpty()) {
                builder.addRoute("0.0.0.0", 1)
                builder.addRoute("128.0.0.0", 1)
            } else {
                builder.addRoute(normalizeIpv4Network(v4Addr, prefix4), prefix4)
            }
            addCustomRoutes(builder, customRoutes)

            // DNS
            if (dnsRaw.isNotEmpty()) {
                dnsRaw.split(",").map { it.trim() }.filter { it.isNotEmpty() }.forEach { dns ->
                    try {
                        builder.addDnsServer(dns)
                    } catch (_: Exception) {}
                }
            }

            val pfd = builder.establish()
            if (pfd == null) {
                emitLog(0, "[VpnService] 创建 TUN 网卡失败（establish 返回 null）")
                emitState("error", "创建 VPN 网卡失败")
                stopSelf()
                return
            }
            tunInterface = pfd
            isRunning = true

            val loaded = NativeN2nBridge.tryLoad(version)
            if (!loaded) {
                emitLog(1, "[NativeBridge] 未检测到原生内核库 libn2n_$version.so（当前为阶段 3a 桥接框架，将在阶段 3b 接入 NDK 双内核构建）。")
                emitState("connected", "$supernode（待接入 .so 内核）")
            } else {
                val ok = NativeN2nBridge.start(
                    version = version,
                    tunFd = pfd.fd,
                    profile = profile,
                    protectFd = { fd -> protect(fd) },
                    onLog = { level, msg -> emitLog(level, msg) },
                    onState = { st, detail -> emitState(st, detail) },
                )
                if (!ok) {
                    emitLog(0, "[NativeBridge] 启动 libn2n_$version.so 失败")
                    emitState("error", "启动 $version 内核失败")
                    stopTunnel()
                    stopSelf()
                    return
                }
                emitState("connected", supernode)
            }

            updateNotification("n2nbox · $name", "已连接 ($version) · $supernode")
            if (isForegroundUi) {
                handler.removeCallbacks(pollRunnable)
                handler.post(pollRunnable)
            }
        } catch (e: Exception) {
            emitLog(0, "[VpnService] 启动异常: ${e.message}")
            emitState("error", e.message ?: "启动异常")
            stopTunnel()
            stopSelf()
        }
    }

    private fun stopTunnel() {
        handler.removeCallbacks(pollRunnable)
        val wasRunning = isRunning
        isRunning = false
        try {
            NativeN2nBridge.stop(activeVersion)
        } catch (_: Exception) {}
        try {
            tunInterface?.close()
        } catch (_: Exception) {}
        tunInterface = null
        activeSupernode = ""
        if (wasRunning) {
            emitLog(2, "[VpnService] VPN 隧道已停止")
            emitState("disconnected", "")
        }
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {}
    }

    private fun updateForegroundMode(isForeground: Boolean) {
        isForegroundUi = isForeground
        handler.removeCallbacks(pollRunnable)
        if (isRunning && isForegroundUi) {
            handler.post(pollRunnable)
        }
    }

    private fun queryStatsNow() {
        val stats = NativeN2nBridge.getStats(activeVersion) ?: return
        eventListener?.invoke(
            mapOf(
                "type" to "stats",
                "txBytes" to stats.first,
                "rxBytes" to stats.second,
            )
        )
    }

    private fun queryPeersNow() {
        val raw = NativeN2nBridge.queryMgmt(activeVersion) ?: return
        if (raw.isNotBlank()) {
            eventListener?.invoke(
                mapOf(
                    "type" to "peers",
                    "raw" to raw,
                )
            )
        }
    }

    private fun emitState(status: String, detail: String) {
        eventListener?.invoke(
            mapOf(
                "type" to "state",
                "status" to status,
                "detail" to detail,
            )
        )
    }

    private fun emitLog(level: Int, message: String) {
        eventListener?.invoke(
            mapOf(
                "type" to "log",
                "level" to level,
                "message" to message,
            )
        )
    }

    private fun addCustomRoutes(builder: Builder, customRoutes: String) {
        customRoutes.lines().forEach { rawLine ->
            val line = rawLine.trim()
            if (line.isEmpty() || line.startsWith("#")) return@forEach
            val cidr = line.split(Regex("\\s+via\\s+", RegexOption.IGNORE_CASE))[0].trim()
            val slash = cidr.indexOf('/')
            if (slash <= 0) return@forEach
            val addr = cidr.substring(0, slash).trim()
            val prefix = cidr.substring(slash + 1).trim().toIntOrNull() ?: return@forEach
            try {
                if (addr.contains(':')) {
                    if (prefix in 0..128) builder.addRoute(addr, prefix)
                } else {
                    if (prefix in 0..32) builder.addRoute(normalizeIpv4Network(addr, prefix), prefix)
                }
            } catch (_: Exception) {}
        }
    }

    private fun netmaskToPrefix(mask: String): Int {
        val parts = mask.trim().split('.')
        if (parts.size != 4) return 24
        var bits = 0
        for (p in parts) {
            val v = p.toIntOrNull() ?: return 24
            for (b in 7 downTo 0) {
                if ((v and (1 shl b)) != 0) bits++ else return bits
            }
        }
        return bits
    }

    private fun normalizeIpv4Network(ip: String, prefix: Int): String {
        val parts = ip.trim().split('.')
        if (parts.size != 4) return ip.trim()
        val octets = parts.map { it.toIntOrNull() ?: 0 }
        val p = prefix.coerceIn(0, 32)
        val mask = if (p == 0) 0L else (0xFFFFFFFFL shl (32 - p)) and 0xFFFFFFFFL
        val addr = ((octets[0].toLong() shl 24) or (octets[1].toLong() shl 16) or
            (octets[2].toLong() shl 8) or octets[3].toLong()) and 0xFFFFFFFFL
        val net = addr and mask
        return "${(net ushr 24) and 0xFF}.${(net ushr 16) and 0xFF}.${(net ushr 8) and 0xFF}.${net and 0xFF}"
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                "n2nbox VPN 状态",
                NotificationManager.IMPORTANCE_LOW,
            )
            mgr?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(title: String, content: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java)
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(this, 0, openIntent, piFlags)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle(title)
            .setContentText(content)
            .setSmallIcon(applicationInfo.icon)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }

    private fun updateNotification(title: String, content: String) {
        val mgr = getSystemService(NotificationManager::class.java)
        mgr?.notify(NOTIFICATION_ID, buildNotification(title, content))
    }
}
