package com.ireader.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val SHARE_CHANNEL = "com.ireader.app/share_intent"
        private const val CONFIG_CHANNEL = "com.ireader.app/app_config"
        private const val HARDWARE_KEYS_CHANNEL = "com.ireader.app/hardware_keys"
        private const val EXPORT_CHANNEL = "com.ireader.app/export"

        private const val REQ_OPEN_TREE = 4101
        private const val REQ_CREATE_MARKDOWN = 4102

        private val SUPPORTED_EXTS = setOf(
            "pdf", "epub", "docx", "odt", "pptx", "fb2", "rtf",
            "md", "markdown", "html", "htm", "srt", "txt", "lrc",
            "csv", "json", "log"
        )
        private const val MAX_SAF_DEPTH = 4
    }

    private var shareChannel: MethodChannel? = null
    private var hardwareKeysChannel: MethodChannel? = null
    private var pendingShare: Map<String, String?>? = null

    private var pendingTreeResult: MethodChannel.Result? = null
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null

    private var volumeKeysEnabled = false
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // 1. Incoming Share / Open With intents
        shareChannel = MethodChannel(messenger, SHARE_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "getInitialShare") {
                    result.success(pendingShare)
                    pendingShare = null
                } else {
                    result.notImplemented()
                }
            }
        }

        // 2. Build flavor config + zero-permission SAF folder linking
        MethodChannel(messenger, CONFIG_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBuildConfig" -> {
                    result.success(
                        mapOf(
                            "allowFullScan" to BuildConfig.ALLOW_FULL_SCAN,
                            "flavor" to BuildConfig.FLAVOR
                        )
                    )
                }
                "pickSafFolder" -> {
                    if (pendingTreeResult != null) {
                        result.error("BUSY", "Folder picker already open", null)
                        return@setMethodCallHandler
                    }
                    pendingTreeResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_OPEN_TREE)
                    } catch (e: Exception) {
                        pendingTreeResult = null
                        result.error("UNAVAILABLE", e.message, null)
                    }
                }
                "getLinkedFolders" -> {
                    val folders = contentResolver.persistedUriPermissions
                        .filter { it.isReadPermission }
                        .map { it.uri.toString() }
                    result.success(folders)
                }
                "removeLinkedFolder" -> {
                    val uriStr = call.argument<String>("uri")
                    if (uriStr.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val uri = Uri.parse(uriStr)
                        contentResolver.releasePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "scanLinkedFolders" -> {
                    ioExecutor.execute {
                        val docs = scanPersistedTrees()
                        mainHandler.post { result.success(docs) }
                    }
                }
                "copyContentUriToCache" -> {
                    val uriStr = call.argument<String>("uri")
                    val nameHint = call.argument<String>("fileName")
                    if (uriStr.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        val copied = copyUriToCache(Uri.parse(uriStr), nameHint)
                        mainHandler.post { result.success(copied) }
                    }
                }
                else -> result.notImplemented()
            }
        }

        // 3. Optional hardware volume-key stepping while ReaderScreen is active
        hardwareKeysChannel = MethodChannel(messenger, HARDWARE_KEYS_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "setEnabled" -> {
                        volumeKeysEnabled = call.argument<Boolean>("enabled") ?: false
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // 4. Zero-permission Markdown bookmark export (Share & SAF Save As)
        MethodChannel(messenger, EXPORT_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareMarkdown" -> {
                    val title = call.argument<String>("title") ?: "iReader Bookmarks"
                    val content = call.argument<String>("content") ?: ""
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/markdown"
                        putExtra(Intent.EXTRA_SUBJECT, title)
                        putExtra(Intent.EXTRA_TEXT, content)
                    }
                    try {
                        startActivity(Intent.createChooser(intent, "Export bookmarks"))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_ERROR", e.message, null)
                    }
                }
                "saveMarkdown" -> {
                    if (pendingSaveResult != null) {
                        result.error("BUSY", "Save dialog already open", null)
                        return@setMethodCallHandler
                    }
                    val fileName = call.argument<String>("fileName") ?: "ireader_bookmarks.md"
                    val content = call.argument<String>("content") ?: ""
                    pendingSaveResult = result
                    pendingSaveContent = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "text/markdown"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_CREATE_MARKDOWN)
                    } catch (e: Exception) {
                        pendingSaveResult = null
                        pendingSaveContent = null
                        result.error("SAVE_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        handleIntent(intent, emitLive = false)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (volumeKeysEnabled &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                val dir = if (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down"
                hardwareKeysChannel?.invokeMethod(
                    "onVolumeKey",
                    mapOf("direction" to dir, "repeat" to event.repeatCount)
                )
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_OPEN_TREE) {
            val cb = pendingTreeResult
            pendingTreeResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                try {
                    contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                    cb?.success(uri.toString())
                } catch (e: Exception) {
                    cb?.error("PERMISSION_ERROR", e.message, null)
                }
            } else {
                cb?.success(null)
            }
        } else if (requestCode == REQ_CREATE_MARKDOWN) {
            val cb = pendingSaveResult
            val text = pendingSaveContent
            pendingSaveResult = null
            pendingSaveContent = null
            if (resultCode == Activity.RESULT_OK && data?.data != null && text != null) {
                val uri = data.data!!
                ioExecutor.execute {
                    val ok = try {
                        contentResolver.openOutputStream(uri)?.use { out ->
                            out.write(text.toByteArray(Charsets.UTF_8))
                            out.flush()
                        } != null
                    } catch (_: Exception) {
                        false
                    }
                    mainHandler.post { cb?.success(ok) }
                }
            } else {
                cb?.success(false)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent, emitLive = true)
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun handleIntent(intent: Intent?, emitLive: Boolean) {
        if (intent == null) return
        val payload: Map<String, String?>? = when (intent.action) {
            Intent.ACTION_SEND -> {
                if (intent.type?.startsWith("text/") == true) {
                    val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                    if (!text.isNullOrBlank()) {
                        mapOf("type" to "text", "value" to text, "fileName" to null)
                    } else null
                } else null
            }
            Intent.ACTION_VIEW -> {
                val uri = intent.data
                if (uri != null) copyUriToCache(uri, null) else null
            }
            else -> null
        }

        if (payload != null) {
            if (emitLive && shareChannel != null) {
                shareChannel?.invokeMethod("onIncomingShare", payload)
            } else {
                pendingShare = payload
            }
        }
    }

    private fun scanPersistedTrees(): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val seenUris = mutableSetOf<String>()

        fun walkTree(treeUri: Uri, parentDocId: String, depth: Int) {
            if (depth > MAX_SAF_DEPTH) return
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
            val projection = arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_SIZE,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED
            )
            try {
                contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                    val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                    val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                    val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                    val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                    while (cursor.moveToNext()) {
                        val docId = if (idIdx >= 0) cursor.getString(idIdx) ?: continue else continue
                        val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: continue else continue
                        if (name.startsWith(".")) continue
                        val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) ?: "" else ""

                        if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                            walkTree(treeUri, docId, depth + 1)
                        } else {
                            val dot = name.lastIndexOf('.')
                            if (dot <= 0 || dot == name.length - 1) continue
                            val ext = name.substring(dot + 1).lowercase()
                            if (ext !in SUPPORTED_EXTS) continue
                            val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                            val uriStr = docUri.toString()
                            if (!seenUris.add(uriStr)) continue
                            val size = if (sizeIdx >= 0) cursor.getLong(sizeIdx) else 0L
                            val lastMod = if (modIdx >= 0) cursor.getLong(modIdx) else 0L
                            results.add(
                                mapOf(
                                    "uri" to uriStr,
                                    "name" to name,
                                    "extension" to ext,
                                    "sizeBytes" to size,
                                    "lastModifiedMs" to lastMod
                                )
                            )
                        }
                    }
                }
            } catch (_: Exception) {
                // Ignore inaccessible subfolder
            }
        }

        for (perm in contentResolver.persistedUriPermissions) {
            if (!perm.isReadPermission) continue
            try {
                val rootDocId = DocumentsContract.getTreeDocumentId(perm.uri)
                walkTree(perm.uri, rootDocId, 0)
            } catch (_: Exception) {
                // Ignore revoked/invalid URI
            }
        }

        results.sortByDescending { (it["lastModifiedMs"] as? Long) ?: 0L }
        return results
    }

    private fun copyUriToCache(uri: Uri, nameHint: String?): Map<String, String?>? {
        return try {
            val rawName = nameHint ?: resolveFileName(uri) ?: "shared_document.bin"
            val safeName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
            val cacheFolder = File(cacheDir, "saf_docs").apply { mkdirs() }
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(uri.toString().toByteArray(Charsets.UTF_8))
            val uniquePrefix = digest.take(6).joinToString("") { "%02x".format(it) }
            val outFile = File(cacheFolder, "${uniquePrefix}_$safeName")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            pruneCacheFolder(cacheFolder)
            mapOf("type" to "file", "value" to outFile.absolutePath, "fileName" to safeName)
        } catch (_: Exception) {
            null
        }
    }

    private fun pruneCacheFolder(folder: File, maxFiles: Int = 25, maxBytes: Long = 150L * 1024 * 1024) {
        try {
            val files = folder.listFiles()?.filter { it.isFile }?.sortedBy { it.lastModified() } ?: return
            var totalBytes = files.sumOf { it.length() }
            var remaining = files.size
            for (file in files) {
                if (remaining <= maxFiles && totalBytes <= maxBytes) break
                val len = file.length()
                if (file.delete()) {
                    totalBytes -= len
                    remaining--
                }
            }
        } catch (_: Exception) {
            // Best-effort cache pruning.
        }
    }

    private fun resolveFileName(uri: Uri): String? {
        if (uri.scheme == "content") {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) return cursor.getString(idx)
                }
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }
}
