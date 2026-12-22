package com.nusacode.ncode

import android.Manifest
import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private var safBridge: SafImportBridge? = null
    private var devServerChannel: MethodChannel? = null
    private var nodeRuntimeChannel: MethodChannel? = null
    private var devServerReceiver: BroadcastReceiver? = null

    private data class NodeLaunchRequest(
        val cwd: String,
        val entry: String,
        val args: ArrayList<String>,
        val env: ArrayList<String>,
        val host: String,
        val port: Int,
        val project: String,
        val profile: String,
        val title: String,
        val text: String,
        val generation: Int,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingNodeLaunch: NodeLaunchRequest? = null
    private var nodeLaunchRunnable: Runnable? = null
    private var nodeLaunchGeneration = 0
    private var nodeLaunchAttempts = 0
    private var nodeLaunchTicks = 0
    private var lastNodeLaunchAttempt = 0L
    private var staleNodePid: Int? = null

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
                        val args = toStringList(call.argument<Any?>("args"))
                        val env = toStringList(call.argument<Any?>("env"))
                        val existing = NodeRuntimeFiles.readStatus(this)
                        val existingPort = existing["port"]?.toIntOrNull()
                        val existingNodePid = findNodeProcessPid()
                        val sameRunningRequest =
                            existing["state"] == "running" &&
                                existing["cwd"] == cwd &&
                                existing["entry"] == entry &&
                                existing["host"] == host &&
                                existingPort == port &&
                                existingNodePid != null &&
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
                        // Batalkan retry/antrean start sebelumnya.
                        nodeLaunchRunnable?.let {
                            mainHandler.removeCallbacks(it)
                        }
                        nodeLaunchRunnable = null
                        nodeLaunchGeneration += 1
                        val generation = nodeLaunchGeneration
                        nodeLaunchAttempts = 0
                        nodeLaunchTicks = 0
                        lastNodeLaunchAttempt = System.currentTimeMillis()
                        staleNodePid =
                            if (sameRunningRequest) null else existingNodePid
                        pendingNodeLaunch = NodeLaunchRequest(
                            cwd = cwd,
                            entry = entry,
                            args = args,
                            env = env,
                            host = host,
                            port = port,
                            project = project,
                            profile = profile,
                            title = title,
                            text = text,
                            generation = generation,
                        )
                        scheduleNodeLaunch(
                            delayMs = 0L,
                            generation = generation,
                            waitForOldProcess = !sameRunningRequest,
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
                    cancelPendingNodeLaunch()
                    NodeRuntimeService.stop(this)
                    result.success(null)
                }
                "status" -> {
                    val now = System.currentTimeMillis()
                    val rawNodePid = findNodeProcessPid()
                    if (staleNodePid != null && rawNodePid == null) {
                        staleNodePid = null
                    }
                    val map = NodeRuntimeFiles.mutateStatus(this) { status ->
                        val state = status["state"]
                        if (state != "running" &&
                            state != "starting" &&
                            state != "error"
                        ) {
                            return@mutateStatus false
                        }
                        val pid = status["pid"]?.toIntOrNull()
                        val startedAt =
                            status["startedAt"]?.toLongOrNull() ?: 0L
                        val nodePid =
                            if (rawNodePid != null && rawNodePid != staleNodePid) {
                                rawNodePid
                            } else {
                                null
                            }
                        val pidAlive = isNodeProcessAlive(pid)
                        when {
                            state == "starting" && nodePid != null &&
                                (now - startedAt >= NODE_PROMOTE_MS ||
                                    status["pid"] == nodePid.toString()) -> {
                                // Layanan :node sudah hidup tetapi status
                                // sempat tertimpa "starting"; pulihkan.
                                status["state"] = "running"
                                status["pid"] = nodePid.toString()
                                status["exitCode"] = ""
                                status["error"] = ""
                                true
                            }
                            state == "error" &&
                                status["error"] == "service_unresponsive" &&
                                nodePid != null -> {
                                // Layanan mulai terlambat; pulihkan UI.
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
                                now - startedAt > NODE_START_TIMEOUT_MS -> {
                                status["state"] = "error"
                                status["error"] = "service_unresponsive"
                                true
                            }
                            else -> false
                        }
                    }
                    if (map["state"] == "stopped") {
                        cancelPendingNodeLaunch()
                    } else {
                        retryNodeLaunchIfNeeded(map)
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

    private fun cancelPendingNodeLaunch() {
        nodeLaunchGeneration += 1
        pendingNodeLaunch = null
        nodeLaunchRunnable?.let { mainHandler.removeCallbacks(it) }
        nodeLaunchRunnable = null
        staleNodePid = null
    }

    private fun scheduleNodeLaunch(
        delayMs: Long,
        generation: Int,
        waitForOldProcess: Boolean,
    ) {
        nodeLaunchRunnable?.let { mainHandler.removeCallbacks(it) }
        val runnable = object : Runnable {
            override fun run() {
                if (generation != nodeLaunchGeneration) {
                    return
                }
                val request = pendingNodeLaunch
                if (request == null || request.generation != generation) {
                    return
                }
                if (waitForOldProcess) {
                    val oldPid = findNodeProcessPid()
                    val waitingForStale =
                        oldPid != null && oldPid == staleNodePid
                    if (waitingForStale) {
                        // Proses :node lama masih mati perlahan. Hentikan
                        // dulu dan tunggu sebentar supaya intent start baru
                        // tidak dikirim ke proses yang sedang dibunuh.
                        if (nodeLaunchTicks == 0) {
                            try {
                                stopService(
                                    Intent(
                                        this@MainActivity,
                                        NodeRuntimeService::class.java,
                                    ),
                                )
                            } catch (_: Exception) {
                                // Proses mungkin sudah hilang.
                            }
                        }
                        if (nodeLaunchTicks < 40) {
                            nodeLaunchTicks += 1
                            scheduleNodeLaunch(
                                delayMs = 100L,
                                generation = generation,
                                waitForOldProcess = true,
                            )
                        } else {
                            staleNodePid = null
                            scheduleNodeLaunch(
                                delayMs = 0L,
                                generation = generation,
                                waitForOldProcess = false,
                            )
                        }
                        return
                    }
                    staleNodePid = null
                }
                sendNodeStartIntent(request)
            }
        }
        nodeLaunchRunnable = runnable
        mainHandler.postDelayed(runnable, delayMs)
    }

    private fun sendNodeStartIntent(request: NodeLaunchRequest) {
        val now = System.currentTimeMillis()
        lastNodeLaunchAttempt = now
        nodeLaunchAttempts += 1
        try {
            NodeRuntimeService.start(
                this,
                request.cwd,
                request.entry,
                request.args,
                request.env,
                request.host,
                request.port,
                request.project,
                request.profile,
                request.title,
                request.text,
            )
        } catch (t: Throwable) {
            val message = "${t.javaClass.simpleName}: " +
                (t.message ?: "no detail")
            NodeRuntimeFiles.appendLog(
                this,
                "[ncode] start layanan gagal: $message\n",
            )
            if (nodeLaunchAttempts < 10 &&
                request.generation == nodeLaunchGeneration
            ) {
                scheduleNodeLaunch(
                    delayMs = 800L,
                    generation = request.generation,
                    waitForOldProcess = false,
                )
            }
        }
    }

    private fun retryNodeLaunchIfNeeded(status: Map<String, String>) {
        val state = status["state"]
        val error = status["error"]
        val starting = state == "starting"
        val unresponsive =
            state == "error" && error == "service_unresponsive"
        if (!starting && !unresponsive) {
            return
        }
        val request = pendingNodeLaunch ?: return
        if (request.generation != nodeLaunchGeneration) {
            return
        }
        if (findNodeProcessPid() != null) {
            return
        }
        val now = System.currentTimeMillis()
        if (now - lastNodeLaunchAttempt < NODE_LAUNCH_RETRY_MS) {
            return
        }
        // Saat masih "starting" batasi retry sampai batas waktu start;
        // setelah error unresponsive tetap coba pulihkan selama beberapa
        // menit supaya layanan yang tertunda Android bisa tersambung lagi.
        val maxAttempts =
            if (unresponsive) NODE_RETRY_MAX_UNRESPONSIVE else 12
        if (nodeLaunchAttempts >= maxAttempts) {
            return
        }
        sendNodeStartIntent(request)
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
        private const val NODE_START_TIMEOUT_MS = 30000L
        private const val NODE_PROMOTE_MS = 1200L
        private const val NODE_LAUNCH_RETRY_MS = 2000L
        private const val NODE_RETRY_MAX_UNRESPONSIVE = 200
    }
}
