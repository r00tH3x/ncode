package com.nusacode.ncode

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private var safBridge: SafImportBridge? = null
    private var devServerChannel: MethodChannel? = null
    private var nodeRuntimeChannel: MethodChannel? = null
    private var devServerReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val safChannel = MethodChannel(messenger, SafImportBridge.CHANNEL)
        safBridge = SafImportBridge(this, safChannel).also { it.register() }

        val serverChannel = MethodChannel(messenger, "com.nusacode.ncode/dev_server")
        devServerChannel = serverChannel
        serverChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val title = call.argument<String>("title") ?: "Ncode Dev Server"
                    val text = call.argument<String>("text") ?: "Server berjalan"
                    requestNotificationPermissionIfNeeded()
                    DevServerService.start(this, title, text)
                    result.success(null)
                }
                "stop" -> {
                    DevServerService.stop(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val nodeChannel = MethodChannel(messenger, "com.nusacode.ncode/node_runtime")
        nodeRuntimeChannel = nodeChannel
        nodeChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val cwd = call.argument<String>("cwd")?.trim().orEmpty()
                    val entry = call.argument<String>("entry")?.trim().orEmpty()
                    val host = call.argument<String>("host") ?: "127.0.0.1"
                    val port = (call.argument<Number>("port") ?: 0).toInt()
                    val project = call.argument<String>("project") ?: ""
                    val profile = call.argument<String>("profile") ?: ""
                    val title = call.argument<String>("title")
                        ?: "Ncode Dev Server"
                    val text = call.argument<String>("text")
                        ?: "Node.js berjalan"
                    if (cwd.isEmpty() || entry.isEmpty()) {
                        result.error(
                            "NODE_BAD_REQUEST",
                            "missing cwd or entry",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    try {
                        requestNotificationPermissionIfNeeded()
                        NodeRuntimeFiles.resetStatus(this)
                        NodeRuntimeFiles.writeStatus(
                            this,
                            mapOf(
                                "state" to "starting",
                                "pid" to "",
                                "exitCode" to "",
                                "error" to "",
                                "startedAt" to System.currentTimeMillis(),
                                "cwd" to cwd,
                                "entry" to entry,
                                "host" to host,
                                "port" to port,
                                "project" to project,
                                "profile" to profile,
                            ),
                        )
                        NodeRuntimeService.start(
                            this,
                            cwd,
                            entry,
                            toStringList(call.argument<Any?>("args")),
                            toStringList(call.argument<Any?>("env")),
                            host,
                            port,
                            project,
                            profile,
                            title,
                            text,
                        )
                        result.success(null)
                    } catch (error: Exception) {
                        result.error(
                            "NODE_START_FAILED",
                            error.message ?: error.javaClass.simpleName,
                            null,
                        )
                    }
                }
                "stop" -> {
                    NodeRuntimeService.stop(this)
                    result.success(null)
                }
                "status" -> {
                    val map = HashMap(NodeRuntimeFiles.readStatus(this))
                    val state = map["state"]
                    if (state == "running" || state == "starting") {
                        val pid = map["pid"]?.toIntOrNull()
                        val startedAt = map["startedAt"]?.toLongOrNull() ?: 0L
                        val pidAlive = pid != null && pid > 0 &&
                            File("/proc/$pid").exists()
                        val stale = if (state == "running") {
                            !pidAlive
                        } else {
                            pid == null &&
                                System.currentTimeMillis() - startedAt > 10000L
                        }
                        if (stale) {
                            if (state == "running") {
                                map["state"] = "exited"
                                map["pid"] = ""
                                map["exitCode"] = ""
                                map["error"] = "process_exit_without_code"
                                NodeRuntimeFiles.writeStatus(
                                    this,
                                    mapOf(
                                        "state" to "exited",
                                        "pid" to "",
                                        "exitCode" to "",
                                        "error" to "process_exit_without_code",
                                    ),
                                )
                            } else {
                                map["state"] = "error"
                                map["error"] = "service_unresponsive"
                                NodeRuntimeFiles.writeStatus(
                                    this,
                                    mapOf(
                                        "state" to "error",
                                        "error" to "service_unresponsive",
                                    ),
                                )
                            }
                        }
                    }
                    result.success(map)
                }
                "readLogs" -> {
                    result.success(NodeRuntimeFiles.readLogs(this))
                }
                "clearLogs" -> {
                    NodeRuntimeFiles.clearLogs(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == DevServerService.ACTION_NATIVE_STOP) {
                    devServerChannel?.invokeMethod("onNativeStop", null)
                }
            }
        }
        devServerReceiver = receiver
        val filter = IntentFilter(DevServerService.ACTION_NATIVE_STOP)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(receiver, filter)
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_NOTIFICATION,
            )
        }
    }

    override fun onDestroy() {
        devServerReceiver?.let { receiver ->
            try {
                unregisterReceiver(receiver)
            } catch (_: IllegalArgumentException) {
                // Sudah tidak terdaftar.
            }
        }
        devServerReceiver = null
        devServerChannel?.setMethodCallHandler(null)
        devServerChannel = null
        nodeRuntimeChannel?.setMethodCallHandler(null)
        nodeRuntimeChannel = null
        super.onDestroy()
    }

    private fun toStringList(raw: Any?): ArrayList<String> {
        val result = ArrayList<String>()
        if (raw is List<*>) {
            for (item in raw) {
                if (item != null) {
                    result.add(item.toString())
                }
            }
        }
        return result
    }

    @Deprecated("Deprecated in FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (safBridge?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    companion object {
        private const val REQUEST_NOTIFICATION = 0x5A12
    }
}
