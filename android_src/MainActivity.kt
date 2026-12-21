package com.nusacode.ncode

import android.Manifest
import android.app.ActivityManager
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
                        val existing = NodeRuntimeFiles.readStatus(this)
                        val existingPort = existing["port"]?.toIntOrNull()
                        val sameRunningRequest =
                            existing["state"] == "running" &&
                                existing["cwd"] == cwd &&
                                existing["entry"] == entry &&
                                existing["host"] == host &&
                                existingPort == port &&
                                isNodeProcessAlive(
                                    existing["pid"]?.toIntOrNull(),
                                )
                        if (!sameRunningRequest) {
                            NodeRuntimeFiles.replaceStatus(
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
                        }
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
                    val map = NodeRuntimeFiles.mutateStatus(this) { status ->
                        val state = status["state"]
                        if (state != "running" && state != "starting") {
                            return@mutateStatus false
                        }
                        val pid = status["pid"]?.toIntOrNull()
                        val startedAt =
                            status["startedAt"]?.toLongOrNull() ?: 0L
                        val nodePid = findNodeProcessPid()
                        val pidAlive = isNodeProcessAlive(pid)
                        when {
                            state == "starting" && nodePid != null -> {
                                // Layanan :node sudah hidup tetapi status
                                // sempat tertimpa "starting"; pulihkan.
                                status["state"] = "running"
                                status["pid"] = nodePid.toString()
                                status["exitCode"] = ""
                                status["error"] = ""
                                true
                            }
                            state == "running" && !pidAlive &&
                                nodePid != null -> {
                                status["pid"] = nodePid.toString()
                                status["exitCode"] = ""
                                status["error"] = ""
                                true
                            }
                            state == "running" && !pidAlive -> {
                                status["state"] = "exited"
                                status["pid"] = ""
                                status["exitCode"] = ""
                                status["error"] =
                                    "process_exit_without_code"
                                true
                            }
                            state == "starting" &&
                                System.currentTimeMillis() - startedAt >
                                    NODE_START_TIMEOUT_MS -> {
                                status["state"] = "error"
                                status["error"] = "service_unresponsive"
                                true
                            }
                            else -> false
                        }
                    }
                    result.success(HashMap(map))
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

    private fun findNodeProcessPid(): Int? {
        try {
            val manager =
                getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val expected = "$packageName:node"
            val processes = manager.runningAppProcesses ?: return null
            for (info in processes) {
                if (info.processName == expected && info.pid > 0) {
                    return info.pid
                }
            }
        } catch (_: Exception) {
            // Izin proses bisa dibatasi; pakai fallback /proc.
        }
        return null
    }

    private fun isNodeProcessAlive(pid: Int?): Boolean {
        if (findNodeProcessPid() != null) {
            return true
        }
        if (pid == null || pid <= 0) {
            return false
        }
        return try {
            File("/proc/$pid").exists()
        } catch (_: Exception) {
            false
        }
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
        private const val NODE_START_TIMEOUT_MS = 20000L
    }
}
