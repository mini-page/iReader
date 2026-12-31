package com.ireader.app

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "com.ireader.app/share_intent"
    private var methodChannel: MethodChannel? = null
    private var pendingShare: Map<String, String?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialShare") {
                result.success(pendingShare)
                pendingShare = null
            } else {
                result.notImplemented()
            }
        }
        handleIntent(intent, emitLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent, emitLive = true)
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
                if (uri != null) copyUriToCache(uri) else null
            }
            else -> null
        }

        if (payload != null) {
            if (emitLive && methodChannel != null) {
                methodChannel?.invokeMethod("onIncomingShare", payload)
            } else {
                pendingShare = payload
            }
        }
    }

    private fun copyUriToCache(uri: Uri): Map<String, String?>? {
        return try {
            val fileName = resolveFileName(uri) ?: "shared_document.pdf"
            val outFile = File(cacheDir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            mapOf("type" to "file", "value" to outFile.absolutePath, "fileName" to fileName)
        } catch (_: Exception) {
            null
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
