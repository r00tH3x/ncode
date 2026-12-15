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

class MainActivity : FlutterActivity() {

    private var safBridge: SafImportBridge? = null
    private var devServerChannel: MethodChannel? = null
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
        super.onDestroy()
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
