package com.nusacode.ncode

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Process
import androidx.annotation.Keep
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile

/**
 * Layanan foreground untuk runtime Node.js tertanam.
 *
 * Sengaja berjalan di proses terpisah (`:node`) supaya `chdir`, `process.exit`,
 * dan crash Node tidak memengaruhi proses UI Flutter. Menghentikan layanan
 * akan mematikan proses `:node` beserta thread Node di dalamnya.
 */
@Keep
class NodeRuntimeService : Service() {

    private var nodeThread: Thread? = null

    @Volatile
    private var stopping = false

    private var nodeEverStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        try {
            createChannel()
        } catch (t: Throwable) {
            NodeRuntimeFiles.appendLog(
                this,
                "[ncode] notification channel failed: " +
                    "${t.javaClass.simpleName}: ${t.message}\n",
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopping = true
                NodeRuntimeFiles.mutateStatus(this) { status ->
                    // Jangan timpa permintaan start baru yang datang
                    // berbarengan dengan proses lama yang sedang berhenti.
                    if (status["state"] == "starting") {
                        return@mutateStatus false
                    }
                    status["state"] = "stopped"
                    status["pid"] = ""
                    status["exitCode"] = ""
                    status["error"] = ""
                    true
                }
                stopForegroundCompat()
                stopSelf()
                Handler(Looper.getMainLooper()).postDelayed(
                    { Process.killProcess(Process.myPid()) },
                    250,
                )
                return START_NOT_STICKY
            }
            ACTION_START -> {
                if (stopping) {
                    NodeRuntimeFiles.appendLog(
                        this,
                        "[ncode] start ignored; service is stopping\n",
                    )
                    return START_NOT_STICKY
                }
                if (nodeThread != null) {
                    // Permintaan start ganda saat :node masih berjalan:
                    // jangan biarkan status tertahan di "starting".
                    NodeRuntimeFiles.writeStatus(
                        this,
                        mapOf(
                            "state" to "running",
                            "pid" to Process.myPid(),
                            "exitCode" to "",
                            "error" to "",
                        ),
                    )
                    NodeRuntimeFiles.appendLog(
                        this,
                        "[ncode] duplicate start ignored; Node.js is running\n",
                    )
                    return START_NOT_STICKY
                }
                nodeEverStarted = true
                val cwd = intent.getStringExtra(EXTRA_CWD) ?: ""
                val entry = intent.getStringExtra(EXTRA_ENTRY) ?: ""
                val args = intent.getStringArrayListExtra(EXTRA_ARGS)
                    ?: ArrayList()
                val env = intent.getStringArrayListExtra(EXTRA_ENV)
                    ?: ArrayList()
                val host = intent.getStringExtra(EXTRA_HOST) ?: "127.0.0.1"
                val port = intent.getIntExtra(EXTRA_PORT, 0)
                val project = intent.getStringExtra(EXTRA_PROJECT) ?: ""
                val profile = intent.getStringExtra(EXTRA_PROFILE) ?: ""
                val title = intent.getStringExtra(EXTRA_TITLE)
                    ?: "Ncode Dev Server"
                val text = intent.getStringExtra(EXTRA_TEXT)
                    ?: "Node.js berjalan"

                if (cwd.isEmpty() || entry.isEmpty()) {
                    NodeRuntimeFiles.writeStatus(
                        this,
                        mapOf(
                            "state" to "error",
                            "pid" to "",
                            "error" to "missing_start_arguments",
                        ),
                    )
                    stopSelf()
                    return START_NOT_STICKY
                }

                val logFile = NodeRuntimeFiles.logFile(this)
                logFile.parentFile?.mkdirs()
                try {
                    FileOutputStream(logFile, false).close()
                } catch (_: Exception) {
                    // Native akan mencoba membuka file log lagi.
                }
                try {
                    startForegroundCompat(title, text)
                } catch (t: Throwable) {
                    val message = "${t.javaClass.simpleName}: " +
                        (t.message ?: "no detail")
                    NodeRuntimeFiles.appendLog(
                        this,
                        "[ncode] startForeground failed: $message\n",
                    )
                    NodeRuntimeFiles.writeStatus(
                        this,
                        mapOf(
                            "state" to "error",
                            "pid" to "",
                            "error" to message,
                        ),
                    )
                    stopSelf()
                    return START_NOT_STICKY
                }
                NodeRuntimeFiles.writeStatus(
                    this,
                    mapOf(
                        "state" to "running",
                        "pid" to Process.myPid(),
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

                val envList = ArrayList<String>()
                envList.addAll(env)
                envList.add("TMPDIR=${cacheDir.absolutePath}")
                envList.add("HOME=${filesDir.absolutePath}")
                val argv = ArrayList<String>()
                argv.add("node")
                argv.add(entry)
                argv.addAll(args)

                nodeThread = Thread({
                    try {
                        NodeRuntimeFiles.appendLog(
                            this,
                            "[ncode] memuat libnode...\n",
                        )
                        System.loadLibrary("node")
                        NodeRuntimeFiles.appendLog(
                            this,
                            "[ncode] memuat jembatan native...\n",
                        )
                        System.loadLibrary("node_bridge")
                        NodeRuntimeFiles.appendLog(
                            this,
                            "[ncode] memanggil node::Start...\n",
                        )
                        val code = nativeStart(
                            argv.toTypedArray(),
                            cwd,
                            envList.toTypedArray(),
                            logFile.absolutePath,
                        )
                        NodeRuntimeFiles.writeStatus(
                            this,
                            mapOf(
                                "state" to "exited",
                                "pid" to "",
                                "exitCode" to code,
                                "error" to "",
                            ),
                        )
                    } catch (t: Throwable) {
                        val message = "${t.javaClass.simpleName}: " +
                            (t.message ?: "no detail")
                        NodeRuntimeFiles.appendLog(
                            this,
                            "[ncode] Node.js start failed: $message\n",
                        )
                        NodeRuntimeFiles.writeStatus(
                            this,
                            mapOf(
                                "state" to "error",
                                "pid" to "",
                                "error" to message,
                            ),
                        )
                    } finally {
                        Handler(Looper.getMainLooper()).post {
                            stopForegroundCompat()
                            stopSelf()
                        }
                    }
                }, "ncode-node-runtime")
                try {
                    nodeThread?.start()
                } catch (t: Throwable) {
                    nodeThread = null
                    val message = "${t.javaClass.simpleName}: " +
                        (t.message ?: "no detail")
                    NodeRuntimeFiles.appendLog(
                        this,
                        "[ncode] thread start failed: $message\n",
                    )
                    NodeRuntimeFiles.writeStatus(
                        this,
                        mapOf(
                            "state" to "error",
                            "pid" to "",
                            "error" to message,
                        ),
                    )
                    stopForegroundCompat()
                    stopSelf()
                }
                return START_NOT_STICKY
            }
            else -> return START_NOT_STICKY
        }
    }

    override fun onDestroy() {
        stopForegroundCompat()
        val shouldKillProcess = nodeEverStarted || nodeThread != null
        super.onDestroy()
        if (shouldKillProcess) {
            // Thread Node/libuv tidak bisa dihentikan dengan aman dari Java.
            // Selalu matikan proses :node saat layanan berhenti supaya start
            // berikutnya memakai proses baru yang bersih; node::Start tidak
            // dirancang dipanggil ulang di proses yang sama. Status dan log
            // sudah ditulis sinkron ke file sebelum titik ini.
            Process.killProcess(Process.myPid())
        }
    }

    @Keep
    private external fun nativeStart(
        args: Array<String>,
        cwd: String,
        env: Array<String>,
        logPath: String,
    ): Int

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Ncode Dev Server",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Node.js Dev Server Ncode sedang berjalan"
                    setShowBadge(false)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(title: String, text: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val contentIntent = PendingIntent.getActivity(this, 1, openIntent, flags)
        val stopIntent = Intent(this, NodeRuntimeService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(this, 2, stopIntent, flags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .setContentIntent(contentIntent)
            .addAction(0, "Hentikan", stopPendingIntent)
            .build()
    }

    private fun startForegroundCompat(title: String, text: String) {
        val notification = buildNotification(title, text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(Service.STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    companion object {
        const val CHANNEL_ID = "ncode_dev_server"
        const val NOTIFICATION_ID = 0x4E44
        const val ACTION_START =
            "com.nusacode.ncode.action.START_NODE_RUNTIME"
        const val ACTION_STOP =
            "com.nusacode.ncode.action.STOP_NODE_RUNTIME"
        private const val EXTRA_CWD = "cwd"
        private const val EXTRA_ENTRY = "entry"
        private const val EXTRA_ARGS = "args"
        private const val EXTRA_ENV = "env"
        private const val EXTRA_HOST = "host"
        private const val EXTRA_PORT = "port"
        private const val EXTRA_PROJECT = "project"
        private const val EXTRA_PROFILE = "profile"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"

        fun start(
            context: Context,
            cwd: String,
            entry: String,
            args: ArrayList<String>,
            env: ArrayList<String>,
            host: String,
            port: Int,
            project: String,
            profile: String,
            title: String,
            text: String,
        ) {
            val intent = Intent(context, NodeRuntimeService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_CWD, cwd)
                putExtra(EXTRA_ENTRY, entry)
                putStringArrayListExtra(EXTRA_ARGS, args)
                putStringArrayListExtra(EXTRA_ENV, env)
                putExtra(EXTRA_HOST, host)
                putExtra(EXTRA_PORT, port)
                putExtra(EXTRA_PROJECT, project)
                putExtra(EXTRA_PROFILE, profile)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            // Tulis status lebih dulu supaya UI langsung melihat server berhenti
            // meskipun proses :node dimatikan seketika.
            NodeRuntimeFiles.writeStatus(
                context,
                mapOf(
                    "state" to "stopped",
                    "pid" to "",
                    "exitCode" to "",
                    "error" to "",
                ),
            )
            try {
                context.stopService(Intent(context, NodeRuntimeService::class.java))
            } catch (_: Exception) {
                // Layanan mungkin sudah tidak berjalan.
            }
        }
    }
}

/**
 * File status dan log runtime Node di penyimpanan privat aplikasi.
 *
 * Status berupa teks `kunci=nilai` per baris; dibaca bersama oleh proses UI
 * dan proses `:node`.
 */
internal object NodeRuntimeFiles {
    private const val DIR_NAME = "node_runtime"
    private const val STATUS_NAME = "status.txt"
    private const val LOCK_NAME = "status.lock"
    private const val LOG_NAME = "node.log"
    private const val MAX_LOG_TAIL_BYTES = 65536

    private fun dir(context: Context): File =
        File(context.filesDir, DIR_NAME).apply { mkdirs() }

    fun statusFile(context: Context): File = File(dir(context), STATUS_NAME)

    fun logFile(context: Context): File = File(dir(context), LOG_NAME)

    /**
     * Kunci file lintas proses (UI dan `:node`) supaya read-modify-write
     * status tidak saling menimpa. [block] tidak boleh memanggil method
     * publik yang mengambil kunci yang sama.
     */
    private inline fun <T> withStatusLock(context: Context, block: () -> T): T {
        val lockFile = File(dir(context), LOCK_NAME)
        val raf = try {
            RandomAccessFile(lockFile, "rw")
        } catch (_: Exception) {
            return block()
        }
        raf.use {
            val lock = try {
                it.channel.lock()
            } catch (_: Exception) {
                return block()
            }
            try {
                return block()
            } finally {
                try {
                    lock.release()
                } catch (_: Exception) {
                    // Abaikan.
                }
            }
        }
    }

    private fun resetStatusUnlocked(context: Context) {
        try {
            statusFile(context).delete()
        } catch (_: Exception) {
            // Abaikan.
        }
    }

    fun resetStatus(context: Context) {
        withStatusLock(context) {
            resetStatusUnlocked(context)
        }
    }

    fun replaceStatus(context: Context, values: Map<String, Any?>) {
        withStatusLock(context) {
            resetStatusUnlocked(context)
            writeStatusUnlocked(context, values)
        }
    }

    fun readStatus(context: Context): Map<String, String> {
        return withStatusLock(context) {
            readStatusUnlocked(context)
        }
    }

    /**
     * Membaca dan mengubah status secara atomik lintas proses. [transform]
     * mengembalikan `true` bila [status] diubah dan perlu ditulis balik.
     */
    fun mutateStatus(
        context: Context,
        transform: (MutableMap<String, String>) -> Boolean,
    ): Map<String, String> {
        return withStatusLock(context) {
            val status = LinkedHashMap(readStatusUnlocked(context))
            if (transform(status)) {
                writeStatusUnlocked(context, status)
            }
            status
        }
    }

    private fun readStatusUnlocked(context: Context): Map<String, String> {
        val file = statusFile(context)
        val result = LinkedHashMap<String, String>()
        if (!file.exists()) {
            return result
        }
        try {
            file.readLines(Charsets.UTF_8).forEach { line ->
                val index = line.indexOf('=')
                if (index > 0) {
                    result[line.substring(0, index)] = line.substring(index + 1)
                }
            }
        } catch (_: Exception) {
            // Status rusak dianggap kosong.
        }
        return result
    }

    fun writeStatus(context: Context, values: Map<String, Any?>) {
        withStatusLock(context) {
            writeStatusUnlocked(context, values)
        }
    }

    private fun writeStatusUnlocked(
        context: Context,
        values: Map<String, Any?>,
    ) {
        val merged = LinkedHashMap(readStatusUnlocked(context))
        for ((key, value) in values) {
            merged[key] = (value?.toString() ?: "")
                .replace("\r", " ")
                .replace("\n", " ")
        }
        val dir = dir(context)
        val dest = File(dir, STATUS_NAME)
        val tmp = File(dir, "$STATUS_NAME.tmp.${Process.myPid()}")
        val text = merged.entries.joinToString("\n") {
            "${it.key}=${it.value}"
        }
        try {
            tmp.writeText(text, Charsets.UTF_8)
            if (!tmp.renameTo(dest)) {
                dest.writeText(text, Charsets.UTF_8)
                tmp.delete()
            }
        } catch (_: Exception) {
            try {
                dest.writeText(text, Charsets.UTF_8)
                tmp.delete()
            } catch (_: Exception) {
                // Status gagal ditulis; UI akan menganggap layanan berhenti.
            }
        }
    }

    @Synchronized
    fun appendLog(context: Context, text: String) {
        try {
            logFile(context).appendText(text, Charsets.UTF_8)
        } catch (_: Exception) {
            // Abaikan kegagalan log.
        }
    }

    @Synchronized
    fun clearLogs(context: Context) {
        try {
            FileOutputStream(logFile(context), false).close()
        } catch (_: Exception) {
            // Abaikan.
        }
    }

    @Synchronized
    fun readLogs(context: Context): String {
        val file = logFile(context)
        if (!file.exists()) {
            return ""
        }
        return try {
            val length = file.length()
            if (length <= 0L) {
                return ""
            }
            val start = maxOf(0L, length - MAX_LOG_TAIL_BYTES)
            val size = (length - start).toInt()
            val bytes = ByteArray(size)
            RandomAccessFile(file, "r").use { raf ->
                raf.seek(start)
                raf.readFully(bytes)
            }
            var text = String(bytes, Charsets.UTF_8)
            if (start > 0L) {
                val newline = text.indexOf('\n')
                if (newline >= 0) {
                    text = text.substring(newline + 1)
                }
            }
            text
        } catch (_: Exception) {
            ""
        }
    }
}
