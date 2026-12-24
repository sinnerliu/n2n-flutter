package com.n2nbox.n2n_flutter

/**
 * Android 双内核 JNI 桥接契约（阶段 3a）：
 * 按版本动态加载 `libn2n_v26.so` / `libn2n_v2.so`；
 * 阶段 3b 完成 Android NDK CMake 编译后即可直接启用真实隧道。
 */
object NativeN2nBridge {
    private val loadedVersions = HashMap<String, Boolean>()

    fun tryLoad(version: String): Boolean {
        val key = if (version == "v2") "v2" else "v26"
        loadedVersions[key]?.let { return it }
        return try {
            System.loadLibrary("n2n_$key")
            loadedVersions[key] = true
            true
        } catch (_: UnsatisfiedLinkError) {
            loadedVersions[key] = false
            false
        }
    }

    fun start(
        version: String,
        tunFd: Int,
        profile: Map<String, Any?>,
        protectFd: (Int) -> Boolean,
        onLog: (Int, String) -> Unit,
        onState: (String, String) -> Unit,
    ): Boolean {
        if (!tryLoad(version)) {
            return false
        }
        return try {
            nativeStart(
                tunFd,
                (profile["community"] as? String).orEmpty(),
                (profile["key"] as? String).orEmpty(),
                (profile["cipher"] as? String).orEmpty(),
                (profile["supernode"] as? String).orEmpty(),
                (profile["supernode2"] as? String).orEmpty(),
                (profile["ipv4"] as? String).orEmpty(),
                (profile["netmask"] as? String).orEmpty(),
                (profile["ipv6"] as? String).orEmpty(),
                (profile["defaultGateway"] as? String).orEmpty(),
                (profile["defaultGateway6"] as? String).orEmpty(),
                (profile["customRoutes"] as? String).orEmpty(),
                (profile["mac"] as? String).orEmpty(),
                ((profile["ipFamily"] as? Number)?.toInt() ?: 0),
                ((profile["localPort"] as? Number)?.toInt() ?: 0),
                ((profile["traceLevel"] as? Number)?.toInt() ?: 2),
                ((profile["mtu"] as? Number)?.toInt() ?: 1290),
                ((profile["enableMulticast"] as? Boolean) ?: false),
                ((profile["enableCompress"] as? Boolean) ?: false),
                ((profile["enableRouting"] as? Boolean) ?: true),
                ((profile["headerEncryption"] as? Boolean) ?: false),
                (profile["token"] as? String).orEmpty(),
                ((profile["enableWebSocket"] as? Boolean) ?: false),
                ((profile["enableGamingMode"] as? Boolean) ?: false),
                ((profile["relayStance"] as? Number)?.toInt() ?: 1),
            ) == 0
        } catch (_: UnsatisfiedLinkError) {
            onLog(1, "[NativeBridge] libn2n_$version.so 尚未导出 nativeStart 符号")
            false
        }
    }

    fun stop(version: String) {
        if (loadedVersions[if (version == "v2") "v2" else "v26"] != true) return
        try {
            nativeStop()
        } catch (_: UnsatisfiedLinkError) {}
    }

    fun getStats(version: String): Pair<Long, Long>? {
        if (loadedVersions[if (version == "v2") "v2" else "v26"] != true) return null
        return try {
            val arr = nativeGetStats()
            if (arr != null && arr.size >= 2) Pair(arr[0], arr[1]) else null
        } catch (_: UnsatisfiedLinkError) {
            null
        }
    }

    fun queryMgmt(version: String): String? {
        if (loadedVersions[if (version == "v2") "v2" else "v26"] != true) return null
        return try {
            nativeQueryMgmt()
        } catch (_: UnsatisfiedLinkError) {
            null
        }
    }

    private external fun nativeStart(
        tunFd: Int,
        community: String,
        key: String,
        cipher: String,
        supernode: String,
        supernode2: String,
        ipv4: String,
        netmask: String,
        ipv6: String,
        defaultGw4: String,
        defaultGw6: String,
        customRoutes: String,
        mac: String,
        ipFamily: Int,
        localPort: Int,
        traceLevel: Int,
        mtu: Int,
        enableMulticast: Boolean,
        enableCompress: Boolean,
        enableRouting: Boolean,
        headerEncryption: Boolean,
        token: String,
        enableWs: Boolean,
        enableGaming: Boolean,
        relayStance: Int,
    ): Int

    private external fun nativeStop()
    private external fun nativeGetStats(): LongArray?
    private external fun nativeQueryMgmt(): String?
}
