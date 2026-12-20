package com.nusacode.ncode

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * Jembatan Storage Access Framework (SAF):
 * - impor folder ke penyimpanan aplikasi (`pickAndImportFolder`);
 * - folder eksternal langsung baca/tulis lewat content URI (`pickFolder`,
 *   `listFolder`, `readFile`, `writeFileByPath`, `createFile`,
 *   `deleteDocument`, `releasePermission`).
 *
 * Android 11+ tidak mengizinkan aplikasi membaca folder bersama lewat path
 * biasa, jadi semuanya memakai DocumentsContract tanpa izin storage luas.
 */
class SafImportBridge(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.nusacode.ncode/saf"
        private const val REQUEST_TREE = 0x5A11
        private const val REQUEST_PICK_TREE = 0x5A13
        private const val MAX_DEPTH = 16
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

    private class FileTooLargeException : Exception()

    private var pendingResult: MethodChannel.Result? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var targetPath: String? = null
    private var selecting = false

    fun register() {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickAndImportFolder" -> startPicker(call, result)
            "pickFolder" -> startPickFolder(result)
            "listFolder" -> listFolder(call, result)
            "readFile" -> readFile(call, result)
            "writeFileByPath" -> writeFileByPath(call, result)
            "createFile" -> createFile(call, result)
            "deleteDocument" -> deleteDocument(call, result)
            "releasePermission" -> releasePermission(call, result)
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

    private fun startPickFolder(result: MethodChannel.Result) {
        if (selecting) {
            result.error("busy", "Pemilih folder sedang terbuka", null)
            return
        }
        pendingPickResult = result
        selecting = true
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_TREE)
        } catch (error: Exception) {
            reset()
            result.error("picker", error.message ?: "Pemilih folder gagal dibuka", null)
        }
    }

    /** Dipanggil dari MainActivity. Return true kalau request ini milik bridge. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQUEST_PICK_TREE) {
            val pending = pendingPickResult
            reset()
            val uri = data?.data
            if (pending == null) {
                return true
            }
            if (resultCode != Activity.RESULT_OK || uri == null) {
                pending.success(null)
                return true
            }
            try {
                activity.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            } catch (_: Exception) {
                // Sebagian penyedia hanya memberi izin baca atau izin sementara.
                try {
                    activity.contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                } catch (_: Exception) {
                    // Tetap pakai izin sementara selama proses hidup.
                }
            }
            pending.success(
                mapOf(
                    "uri" to uri.toString(),
                    "name" to displayName(uri),
                ),
            )
            return true
        }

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
        pendingPickResult = null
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

    // ---------------------------------------------------------------------
    // Folder eksternal (akses langsung via content URI)
    // ---------------------------------------------------------------------

    private fun listFolder(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        if (uriString.isNullOrBlank()) {
            result.error("args", "uri kosong", null)
            return
        }
        val maxEntries = call.argument<Number>("maxEntries")?.toInt() ?: 1500
        val treeUri = Uri.parse(uriString)

        Thread {
            try {
                val rootId = DocumentsContract.getTreeDocumentId(treeUri)
                val entries = ArrayList<Map<String, Any?>>()
                val truncated = booleanArrayOf(false)
                collectChildren(
                    treeUri,
                    rootId,
                    "",
                    entries,
                    maxEntries.coerceIn(1, 5000),
                    0,
                    truncated,
                )
                activity.runOnUiThread {
                    result.success(
                        mapOf(
                            "rootDocId" to rootId,
                            "entries" to entries,
                            "truncated" to truncated[0],
                        ),
                    )
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("saf", error.message ?: "Gagal membaca folder", null)
                }
            }
        }.start()
    }

    private fun collectChildren(
        treeUri: Uri,
        parentId: String,
        parentPath: String,
        out: MutableList<Map<String, Any?>>,
        maxEntries: Int,
        depth: Int,
        truncated: BooleanArray,
    ) {
        if (depth > MAX_DEPTH || out.size >= maxEntries) {
            truncated[0] = true
            return
        }
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            treeUri,
            parentId,
        )
        val projection = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE,
        )
        val pendingDirs = ArrayList<Pair<String, String>>()
        activity.contentResolver.query(
            childrenUri,
            projection,
            null,
            null,
            null,
        )?.use { cursor ->
            val idIdx = cursor.getColumnIndex(Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(Document.COLUMN_MIME_TYPE)
            val sizeIdx = cursor.getColumnIndex(Document.COLUMN_SIZE)
            while (cursor.moveToNext() && out.size < maxEntries) {
                if (idIdx < 0 || nameIdx < 0) {
                    continue
                }
                val childId = cursor.getString(idIdx) ?: continue
                val rawName = cursor.getString(nameIdx) ?: continue
                val name = sanitize(rawName)
                if (name.isEmpty() || IGNORED_NAMES.contains(name)) {
                    continue
                }
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else null
                val isDir = mime == Document.MIME_TYPE_DIR
                val size = if (!isDir && sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                    cursor.getLong(sizeIdx)
                } else {
                    0L
                }
                val path = if (parentPath.isEmpty()) name else "$parentPath/$name"
                val entry: Map<String, Any?> = mapOf(
                    "path" to path,
                    "docId" to childId,
                    "name" to name,
                    "isDir" to isDir,
                    "size" to size,
                    "mime" to mime,
                )
                out.add(entry)
                if (isDir) {
                    pendingDirs.add(Pair(childId, path))
                }
            }
        }
        if (out.size >= maxEntries) {
            truncated[0] = true
            return
        }
        for (pair in pendingDirs) {
            if (out.size >= maxEntries) {
                truncated[0] = true
                return
            }
            collectChildren(
                treeUri,
                pair.first,
                pair.second,
                out,
                maxEntries,
                depth + 1,
                truncated,
            )
        }
    }

    private fun readFile(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        val docId = call.argument<String>("docId")
        if (uriString.isNullOrBlank() || docId.isNullOrBlank()) {
            result.error("args", "uri/docId kosong", null)
            return
        }
        val maxBytes = call.argument<Number>("maxBytes")?.toInt()
            ?: 16 * 1024 * 1024
        val treeUri = Uri.parse(uriString)

        Thread {
            try {
                val docUri = DocumentsContract.buildDocumentUriUsingTree(
                    treeUri,
                    docId,
                )
                val output = ByteArrayOutputStream()
                val input = activity.contentResolver.openInputStream(docUri)
                    ?: throw IllegalStateException("Tidak bisa membuka file")
                input.use { stream ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0
                    while (true) {
                        val read = stream.read(buffer)
                        if (read <= 0) {
                            break
                        }
                        total += read
                        if (total > maxBytes) {
                            throw FileTooLargeException()
                        }
                        output.write(buffer, 0, read)
                    }
                }
                val bytes = output.toByteArray()
                activity.runOnUiThread { result.success(bytes) }
            } catch (_: FileTooLargeException) {
                activity.runOnUiThread {
                    result.error("too_large", "File terlalu besar", maxBytes)
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("saf", error.message ?: "Gagal membaca file", null)
                }
            }
        }.start()
    }

    private fun writeFileByPath(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        val relativePath = call.argument<String>("path")
        if (uriString.isNullOrBlank() || relativePath.isNullOrBlank()) {
            result.error("args", "uri/path kosong", null)
            return
        }
        val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
        val treeUri = Uri.parse(uriString)

        Thread {
            try {
                val parts = relativePath.split('/').filter { it.isNotEmpty() }
                if (parts.isEmpty() || parts.any {
                        it == "." || it == ".." || it.contains('\\') || it.contains('\u0000')
                    }) {
                    throw IllegalArgumentException("Path tidak valid")
                }
                var parentId = DocumentsContract.getTreeDocumentId(treeUri)
                for (index in 0 until parts.size - 1) {
                    val existing = findChild(treeUri, parentId, parts[index], true)
                    parentId = if (existing != null) {
                        existing
                    } else {
                        val parentUri = DocumentsContract.buildDocumentUriUsingTree(
                            treeUri,
                            parentId,
                        )
                        val created = DocumentsContract.createDocument(
                            activity.contentResolver,
                            parentUri,
                            Document.MIME_TYPE_DIR,
                            parts[index],
                        ) ?: throw IllegalStateException("Gagal membuat folder")
                        DocumentsContract.getDocumentId(created)
                    }
                }
                val leaf = parts.last()
                val existingDocId = findChild(treeUri, parentId, leaf, false)
                val docId = if (existingDocId != null) {
                    existingDocId
                } else {
                    val parentUri = DocumentsContract.buildDocumentUriUsingTree(
                        treeUri,
                        parentId,
                    )
                    val created = DocumentsContract.createDocument(
                        activity.contentResolver,
                        parentUri,
                        mimeForName(leaf),
                        leaf,
                    ) ?: throw IllegalStateException("Gagal membuat file")
                    DocumentsContract.getDocumentId(created)
                }
                val docUri = DocumentsContract.buildDocumentUriUsingTree(
                    treeUri,
                    docId,
                )
                var output = try {
                    activity.contentResolver.openOutputStream(docUri, "wt")
                } catch (_: Exception) {
                    null
                }
                if (output == null) {
                    output = activity.contentResolver.openOutputStream(docUri, "w")
                }
                if (output == null) {
                    throw IllegalStateException("Tidak bisa menulis file")
                }
                output.use { stream -> stream.write(bytes) }
                activity.runOnUiThread {
                    result.success(mapOf("docId" to docId))
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("saf", error.message ?: "Gagal menulis file", null)
                }
            }
        }.start()
    }

    private fun createFile(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        val parentDocId = call.argument<String>("parentDocId")
        val name = call.argument<String>("name")?.trim()
        if (uriString.isNullOrBlank() ||
            parentDocId.isNullOrBlank() ||
            name.isNullOrBlank()
        ) {
            result.error("args", "uri/parent/nama kosong", null)
            return
        }
        if (name == "." || name == ".." || name.contains('/') || name.contains('\\')) {
            result.error("args", "Nama file tidak valid", null)
            return
        }
        val mime = call.argument<String>("mime") ?: mimeForName(name)
        val treeUri = Uri.parse(uriString)

        Thread {
            try {
                val parentUri = DocumentsContract.buildDocumentUriUsingTree(
                    treeUri,
                    parentDocId,
                )
                val created = DocumentsContract.createDocument(
                    activity.contentResolver,
                    parentUri,
                    mime,
                    name,
                ) ?: throw IllegalStateException("Gagal membuat file")
                activity.runOnUiThread {
                    result.success(
                        mapOf("docId" to DocumentsContract.getDocumentId(created)),
                    )
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("saf", error.message ?: "Gagal membuat file", null)
                }
            }
        }.start()
    }

    private fun deleteDocument(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        val docId = call.argument<String>("docId")
        if (uriString.isNullOrBlank() || docId.isNullOrBlank()) {
            result.error("args", "uri/docId kosong", null)
            return
        }
        val treeUri = Uri.parse(uriString)

        Thread {
            try {
                val docUri = DocumentsContract.buildDocumentUriUsingTree(
                    treeUri,
                    docId,
                )
                val deleted = DocumentsContract.deleteDocument(
                    activity.contentResolver,
                    docUri,
                )
                activity.runOnUiThread { result.success(deleted) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("saf", error.message ?: "Gagal menghapus item", null)
                }
            }
        }.start()
    }

    private fun releasePermission(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        if (uriString.isNullOrBlank()) {
            result.success(null)
            return
        }
        val uri = Uri.parse(uriString)
        try {
            activity.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Exception) {
            try {
                activity.contentResolver.releasePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (_: Exception) {
                // Izin mungkin hanya sementara atau sudah dicabut sistem.
            }
        }
        result.success(null)
    }

    private fun findChild(
        treeUri: Uri,
        parentId: String,
        name: String,
        dirOnly: Boolean,
    ): String? {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            treeUri,
            parentId,
        )
        val projection = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
        )
        activity.contentResolver.query(
            childrenUri,
            projection,
            null,
            null,
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0) ?: continue
                val display = cursor.getString(1) ?: continue
                if (display != name) {
                    continue
                }
                val mime = cursor.getString(2)
                val isDir = mime == Document.MIME_TYPE_DIR
                if (dirOnly && !isDir) {
                    continue
                }
                if (!dirOnly && isDir) {
                    continue
                }
                return id
            }
        }
        return null
    }

    private fun mimeForName(name: String): String {
        val ext = name.substringAfterLast('.', "").lowercase()
        return when (ext) {
            "png" -> "image/png"
            "jpg", "jpeg" -> "image/jpeg"
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "svg" -> "image/svg+xml"
            "txt", "md", "json", "js", "jsx", "ts", "tsx", "css", "scss",
            "html", "htm", "xml", "yaml", "yml", "py", "java", "kt", "c",
            "h", "cpp", "cs", "php", "sql", "sh", "dart", "go", "rs",
            "swift", "rb" -> "text/plain"
            else -> "application/octet-stream"
        }
    }

    // ---------------------------------------------------------------------
    // Impor folder (salin ke penyimpanan aplikasi)
    // ---------------------------------------------------------------------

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
