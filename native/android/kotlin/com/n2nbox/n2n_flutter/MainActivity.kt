package com.n2nbox.n2n_flutter

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.n2nbox/vpn_method"
        private const val EVENT_CHANNEL = "com.n2nbox/vpn_event"
        private const val REQ_VPN_PREPARE = 10086
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pendingStartProfile: HashMap<String, Any?>? = null
    private var pendingStartResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    N2nVpnService.eventListener = { payload ->
                        mainHandler.post {
                            eventSink?.success(payload)
                        }
                    }
                    // 若服务已在运行，立即同步当前状态
                    if (N2nVpnService.isRunning) {
                        eventSink?.success(
                            mapOf(
                                "type" to "state",
                                "status" to "connected",
                                "detail" to N2nVpnService.activeSupernode,
                            )
                        )
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    N2nVpnService.eventListener = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "startVpn" -> handleStartVpn(call, result)
                    "stopVpn" -> {
                        N2nVpnService.stop(this)
                        result.success(null)
                    }
                    "refreshPeers" -> {
                        N2nVpnService.requestRefreshPeers()
                        result.success(null)
                    }
                    "setForeground" -> {
                        val fg = call.arguments as? Boolean ?: true
                        N2nVpnService.setForeground(fg)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("UNCHECKED_CAST")
    private fun handleStartVpn(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<String, Any?>
        if (args == null) {
            result.error("INVALID_ARGS", "配置参数为空", null)
            return
        }
        val profileMap = HashMap<String, Any?>(args)
        val prepareIntent = VpnService.prepare(this)
        if (prepareIntent != null) {
            pendingStartProfile = profileMap
            pendingStartResult = result
            startActivityForResult(prepareIntent, REQ_VPN_PREPARE)
        } else {
            launchVpnService(profileMap)
            result.success(null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_VPN_PREPARE) {
            val pendingProfile = pendingStartProfile
            val pendingResult = pendingStartResult
            pendingStartProfile = null
            pendingStartResult = null
            if (resultCode == Activity.RESULT_OK && pendingProfile != null) {
                launchVpnService(pendingProfile)
                pendingResult?.success(null)
            } else {
                pendingResult?.error("VPN_DENIED", "用户取消了 VPN 授权", null)
            }
        }
    }

    private fun launchVpnService(profileMap: HashMap<String, Any?>) {
        val intent = Intent(this, N2nVpnService::class.java).apply {
            action = N2nVpnService.ACTION_START
            putExtra(N2nVpnService.EXTRA_PROFILE, profileMap)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }
}
