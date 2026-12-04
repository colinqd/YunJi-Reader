package com.example.yunji

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OperationCanceledException
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.system.Os
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "com.example.yunji/saf"
        const val PICK_DIRECTORY_REQUEST = 0x9001

        // Serializes writes even if the Activity is recreated while a copy is finishing.
        val cacheExecutor = Executors.newSingleThreadExecutor()
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val directoryExecutor = Executors.newFixedThreadPool(2)
    private val activeScans = mutableMapOf<String, CancellationSignal>()
    private var channel: MethodChannel? = null
    private var pendingDirectoryResult: MethodChannel.Result? = null

    // 与 Dart 端 PlatformPath.supportedExtensions 保持一致。
    private val supportedExtensions = setOf(
        "epub", "pdf", "mobi", "azw3", "azw", "txt", "fb2",
        "djvu", "cbr", "cbz", "cb7", "cbt",
        "docx", "md", "markdown", "html", "htm", "xhtml",
        "jpg", "jpeg", "png", "gif", "bmp", "webp",
        "mp3", "wav", "ogg", "flac", "aac", "m4a"
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "readFile", "listFiles", "cancelListFiles" -> {
                        val uri = (call.arguments as? String)?.let(Uri::parse)
                        if (uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT || uri.authority.isNullOrEmpty()) {
                            result.error("INVALID_ARG", "A content URI is required", null)
                            return@setMethodCallHandler
                        }
                        when (call.method) {
                            "readFile" -> {
                                val context = applicationContext
                                val resolver = context.contentResolver
                                runIo(cacheExecutor, result, "CACHE_ERROR") {
                                    // Keep filesDir for stored book paths. New entries never reuse
                                    // the old display-name-only files.
                                    val cache = SafFileCache(File(context.filesDir, "saf_cache")) { from, to ->
                                        Os.rename(from.absolutePath, to.absolutePath)
                                    }
                                    // Tree children inherit the picker grant. Direct file providers
                                    // may only grant temporary access, so still attempt the read.
                                    try {
                                        resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    } catch (_: SecurityException) {}
                                    cache.resolve(uri.toString(), uri.lastPathSegment, { queryMetadata(resolver, uri) }) {
                                        resolver.openInputStream(uri) ?: throw IOException("Provider did not open document")
                                    }.absolutePath
                                }
                            }
                            "listFiles" -> startScan(uri, result)
                            "cancelListFiles" -> {
                                cancelScan(activeScans.remove(uri.toString()))
                                result.success(null)
                            }
                        }
                    }
                    "pickDirectory" -> pickDirectory(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        activeScans.values.forEach(::cancelScan)
        activeScans.clear()
        pendingDirectoryResult?.error("PICK_ERROR", "Directory picker was interrupted", null)
        pendingDirectoryResult = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        directoryExecutor.shutdown()
        super.onDestroy()
    }

    private fun pickDirectory(result: MethodChannel.Result) {
        if (pendingDirectoryResult != null) {
            result.error("ALREADY_ACTIVE", "Directory picker already open", null)
            return
        }
        try {
            pendingDirectoryResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
            startActivityForResult(intent, PICK_DIRECTORY_REQUEST)
        } catch (e: Exception) {
            pendingDirectoryResult = null
            result.error("PICK_ERROR", e.message ?: "Cannot open directory picker", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_DIRECTORY_REQUEST) return
        val pending = pendingDirectoryResult ?: return
        pendingDirectoryResult = null
        if (resultCode == Activity.RESULT_CANCELED) {
            pending.success(null)
            return
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || !DocumentsContract.isTreeUri(uri)) {
            pending.error("PICK_ERROR", "Directory picker did not return a tree URI", null)
            return
        }
        val resolver = applicationContext.contentResolver
        runIo(directoryExecutor, pending, "PICK_ERROR") {
            resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            uri.toString()
        }
    }

    private fun startScan(uri: Uri, result: MethodChannel.Result) {
        if (!DocumentsContract.isTreeUri(uri)) {
            result.error("INVALID_ARG", "A document tree URI is required", null)
            return
        }
        val key = uri.toString()
        if (activeScans.containsKey(key)) {
            result.error("ALREADY_ACTIVE", "Directory scan already running", null)
            return
        }
        val signal = CancellationSignal()
        activeScans[key] = signal
        runIo(directoryExecutor, result, "LIST_ERROR", onFinish = {
            if (activeScans[key] === signal) activeScans.remove(key)
        }) {
            listSafDirectory(uri, signal)
        }
    }

    private fun cancelScan(signal: CancellationSignal?) {
        // CancellationSignal.cancel may call a slow provider over Binder, too.
        if (signal != null) Thread { signal.cancel() }.start()
    }

    private fun runIo(
        executor: java.util.concurrent.Executor,
        result: MethodChannel.Result,
        errorCode: String,
        onFinish: () -> Unit = {},
        operation: () -> Any?
    ) {
        executor.execute {
            val outcome = runCatching(operation)
            mainHandler.post {
                onFinish()
                outcome.fold(result::success) { error ->
                    when (error) {
                        is PartialScan -> result.error("LIST_PARTIAL", error.message, error.details)
                        is OperationCanceledException -> result.error("LIST_CANCELLED", "Directory scan cancelled", null)
                        is SecurityException -> result.error("PERMISSION_DENIED", error.message, null)
                        else -> result.error(errorCode, error.message ?: error.javaClass.simpleName, null)
                    }
                }
            }
        }
    }

    private data class Directory(val id: String, val path: String, val ancestors: Set<String>)

    private class PartialScan(val details: Map<String, Any>) : IOException("Some directories could not be read")

    /** Iterate one directory at a time so provider cursors never nest. */
    private fun listSafDirectory(treeUri: Uri, signal: CancellationSignal): List<Map<String, String>> {
        val resolver = applicationContext.contentResolver
        val rootId = if (DocumentsContract.isDocumentUri(applicationContext, treeUri)) {
            DocumentsContract.getDocumentId(treeUri)
        } else {
            DocumentsContract.getTreeDocumentId(treeUri)
        }
        val directories = ArrayDeque<Directory>()
        directories.add(Directory(rootId, "", setOf(rootId)))
        val files = mutableListOf<Map<String, String>>()
        val failures = mutableListOf<Map<String, String>>()
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        )
        while (directories.isNotEmpty()) {
            signal.throwIfCanceled()
            val directory = directories.removeFirst()
            try {
                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, directory.id)
                val cursor = resolver.query(childrenUri, projection, null, null, null, signal)
                    ?: throw IOException("Provider returned no directory cursor")
                cursor.use {
                    if (it.extras.getBoolean(DocumentsContract.EXTRA_LOADING)) {
                        throw IOException("Provider is still loading this directory; try again")
                    }
                    val idColumn = it.getColumnIndexOrThrow(projection[0])
                    val nameColumn = it.getColumnIndexOrThrow(projection[1])
                    val mimeColumn = it.getColumnIndexOrThrow(projection[2])
                    while (it.moveToNext()) {
                        signal.throwIfCanceled()
                        val id = it.getString(idColumn)
                        val name = it.getString(nameColumn)
                        if (it.getString(mimeColumn) == DocumentsContract.Document.MIME_TYPE_DIR) {
                            val path = if (directory.path.isEmpty()) name else "${directory.path}/$name"
                            if (id in directory.ancestors) {
                                failures.add(mapOf("path" to path, "code" to "LIST_ERROR", "message" to "Provider directory cycle"))
                            } else {
                                directories.add(Directory(id, path, directory.ancestors + id))
                            }
                        } else if (name.substringAfterLast('.', "").lowercase() in supportedExtensions) {
                            files.add(mapOf(
                                "uri" to DocumentsContract.buildDocumentUriUsingTree(treeUri, id).toString(),
                                "name" to name,
                                "path" to directory.path
                            ))
                        }
                    }
                }
            } catch (e: Exception) {
                if (e is OperationCanceledException || directory.id == rootId) throw e
                failures.add(mapOf(
                    "path" to directory.path,
                    "code" to if (e is SecurityException) "PERMISSION_DENIED" else "LIST_ERROR",
                    "message" to (e.message ?: e.javaClass.simpleName)
                ))
            }
        }
        signal.throwIfCanceled()
        if (failures.isNotEmpty()) throw PartialScan(mapOf("files" to files, "failures" to failures))
        return files
    }

    private fun queryMetadata(resolver: ContentResolver, uri: Uri): SafMetadata {
        val standardColumns = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = try {
            resolver.query(uri, standardColumns + DocumentsContract.Document.COLUMN_LAST_MODIFIED, null, null, null)
        } catch (_: IllegalArgumentException) {
            // Generic content providers may reject the DocumentsProvider-only column.
            resolver.query(uri, standardColumns, null, null, null)
        }
        return cursor?.use { document ->
            if (!document.moveToFirst()) return@use null
            fun readLong(column: String): Long? {
                val index = document.getColumnIndex(column)
                return if (index < 0 || document.isNull(index)) null else document.getLong(index)
            }
            val nameColumn = document.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            SafMetadata(
                if (nameColumn < 0) null else document.getString(nameColumn),
                readLong(OpenableColumns.SIZE)?.takeIf { it >= 0L },
                readLong(DocumentsContract.Document.COLUMN_LAST_MODIFIED)?.takeIf { it > 0L }
            )
        } ?: SafMetadata(null, null, null)
    }
}
