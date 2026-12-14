package com.nusacode.ncode

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Menyalin folder dari Storage Access Framework (SAF) ke penyimpanan aplikasi.
 *
 * Android 11+ tidak mengizinkan aplikasi membaca folder bersama lewat path
 * biasa, jadi folder dipilih lewat ACTION_OPEN_DOCUMENT_TREE lalu isinya
 * disalin memakai DocumentFile/DocumentsContract.
 */
class SafImportBridge(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.nusacode.ncode/saf"
        private const val REQUEST_TREE = 0x5A11
        private val IGNORED_NAMES = setOf(
            ".git",
            ".dart_tool",
            ".idea",
            ".vscode",
            ".gradle",
            "node_modules",
            "build",
        )
    }

    private var pendingResult: MethodChannel.Result? = null
    private var targetPath: String? = null
    private var selecting = false

    fun register() {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickAndImportFolder" -> startPicker(call, result)
            else -> result.notImplemented()
        }
    }

    private fun startPicker(call: MethodCall, result: MethodChannel.Result) {
        if (selecting) {
            result.error("busy", "Pemilih folder sedang terbuka", null)
            return
        }
        val target = call.argument<String>("targetPath")
        if (target.isNullOrBlank()) {
            result.error("args", "targetPath kosong", null)
            return
        }

        pendingResult = result
        targetPath = target
        selecting = true

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }

        try {
            activity.startActivityForResult(intent, REQUEST_TREE)
        } catch (error: Exception) {
            reset()
            result.error("picker", error.message ?: "Pemilih folder gagal dibuka", null)
        }
    }

    /** Dipanggil dari MainActivity. Return true kalau request ini milik bridge. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_TREE) {
            return false
        }

        val result = pendingResult
        val target = targetPath
        reset()

        if (result == null) {
            return true
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || target == null) {
            result.success(null)
            return true
        }

        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: Exception) {
            // Sebagian penyedia tidak mendukung izin persisten; salinan tetap
            // dilakukan selama izin sementara masih berlaku.
        }

        Thread {
            try {
                val count = copyTree(uri, File(target))
                val rootName = displayName(uri)
                activity.runOnUiThread {
                    result.success(
                        mapOf("fileCount" to count, "name" to rootName),
                    )
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error(
                        "copy",
                        error.message ?: "Gagal menyalin folder",
                        null,
                    )
                }
            }
        }.start()

        return true
    }

    private fun reset() {
        pendingResult = null
        targetPath = null
        selecting = false
    }

    private fun displayName(treeUri: Uri): String {
        return try {
            val rootId = DocumentsContract.getTreeDocumentId(treeUri)
            val documentUri = DocumentsContract.buildDocumentUriUsingTree(
                treeUri,
                rootId,
            )
            activity.contentResolver.query(
                documentUri,
                arrayOf(Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) ?: "" else ""
            } ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun copyTree(treeUri: Uri, target: File): Int {
        val rootId = DocumentsContract.getTreeDocumentId(treeUri)
        return copyChildren(treeUri, rootId, target)
    }

    private fun copyChildren(
        treeUri: Uri,
        parentDocumentId: String,
        target: File,
    ): Int {
        target.mkdirs()
        var count = 0

        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            treeUri,
            parentDocumentId,
        )
        val projection = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
        )

        activity.contentResolver.query(childrenUri, projection, null, null, null)
            ?.use { cursor ->
                while (cursor.moveToNext()) {
                    val documentId = cursor.getString(0) ?: continue
                    val name = cursor.getString(1) ?: continue
                    val mimeType = cursor.getString(2)
                    val safeName = sanitize(name)
                    if (safeName.isEmpty() || IGNORED_NAMES.contains(safeName)) {
                        continue
                    }

                    if (mimeType == Document.MIME_TYPE_DIR) {
                        count += copyChildren(
                            treeUri,
                            documentId,
                            File(target, safeName),
                        )
                    } else {
                        val documentUri = DocumentsContract.buildDocumentUriUsingTree(
                            treeUri,
                            documentId,
                        )
                        copyFile(documentUri, File(target, safeName))
                        count++
                    }
                }
            }

        return count
    }

    private fun copyFile(documentUri: Uri, target: File) {
        target.parentFile?.mkdirs()
        activity.contentResolver.openInputStream(documentUri)?.use { input ->
            target.outputStream().use { output ->
                input.copyTo(output, 64 * 1024)
            }
        } ?: throw IllegalStateException("Tidak bisa membaca ${target.name}")
    }

    private fun sanitize(name: String): String {
        val cleaned = name.replace("/", "").replace("\\", "").trim()
        return if (cleaned == "." || cleaned == "..") "" else cleaned
    }
}
