package com.example.yunji

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.yunji/saf"
    private val PICK_DIRECTORY_REQUEST = 0x9001

    // 用于保存「选择目录」意图的待处理结果回调
    private var pendingDirectoryResult: MethodChannel.Result? = null

    // 支持的电子书扩展名（与 Dart 端 PlatformPath.supportedExtensions 保持一致）
    private val supportedExtensions = setOf(
        "epub", "pdf", "mobi", "azw3", "azw", "txt", "fb2",
        "djvu", "cbr", "cbz", "cb7", "cbt",
        "docx", "md", "markdown", "html", "htm", "xhtml",
        "jpg", "jpeg", "png", "gif", "bmp", "webp",
        "mp3", "wav", "ogg", "flac", "aac", "m4a"
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        MethodChannel(flutterEngine!!.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readFile" -> {
                        val uriStr = call.arguments as? String
                        if (uriStr == null) {
                            result.error("INVALID_ARG", "URI is null", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val localPath = cacheSafFile(uriStr)
                            if (localPath != null) {
                                result.success(localPath)
                            } else {
                                result.error("CACHE_FAILED", "Cannot cache file: $uriStr", null)
                            }
                        } catch (e: Exception) {
                            result.error("CACHE_ERROR", e.message, null)
                        }
                    }
                    "listFiles" -> {
                        val uriStr = call.arguments as? String
                        if (uriStr == null) {
                            result.error("INVALID_ARG", "URI is null", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val files = listSafDirectory(uriStr)
                            result.success(files)
                        } catch (e: Exception) {
                            result.error("LIST_ERROR", e.message, null)
                        }
                    }
                    "pickDirectory" -> {
                        // 打开 SAF 目录选择器，返回 tree URI 字符串
                        if (pendingDirectoryResult != null) {
                            result.error("ALREADY_ACTIVE", "Directory picker already open", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingDirectoryResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                            intent.addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                            startActivityForResult(intent, PICK_DIRECTORY_REQUEST)
                        } catch (e: Exception) {
                            pendingDirectoryResult = null
                            result.error("PICK_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PICK_DIRECTORY_REQUEST) {
            val pending = pendingDirectoryResult
            pendingDirectoryResult = null
            if (pending == null) return
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri = data.data
                if (uri != null) {
                    // 持久化 URI 权限以备后续扫描
                    try {
                        contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } catch (_: Exception) { /* 某些设备不支持 */ }
                    pending.success(uri.toString())
                } else {
                    pending.success(null)
                }
            } else {
                // 用户取消
                pending.success(null)
            }
        }
    }

    /**
     * 递归扫描 SAF 目录，返回所有支持的电子书文件
     * 返回格式: List<Map<String, String>> 每项包含 "uri"、"name" 和 "path"（相对路径）
     *
     * uri 是 tree 形 root + docId 拼装出来的 document URI，
     * 通过 contentResolver 可直接 openInputStream 读取。
     */
    private fun listSafDirectory(uriStr: String): List<Map<String, String>> {
        return listSafDirectoryRecursive(uriStr, "")
    }

    private fun listSafDirectoryRecursive(uriStr: String, prefix: String): List<Map<String, String>> {
        val results = mutableListOf<Map<String, String>>()
        val rootUri = Uri.parse(uriStr)
        val rootDocId = try {
            DocumentsContract.getDocumentId(rootUri)
        } catch (e: Exception) {
            // 不是 tree URI 时退回用原 URI 自身
            DocumentsContract.getTreeDocumentId(rootUri)
        }
        val childrenUri = try {
            DocumentsContract.buildChildDocumentsUriUsingTree(rootUri, rootDocId)
        } catch (e: Exception) {
            return results
        }

        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        )

        try {
            contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                val nameColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeColumn = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_MIME_TYPE)

                while (cursor.moveToNext()) {
                    val docId = cursor.getString(idColumn)
                    val name = cursor.getString(nameColumn)
                    val mime = cursor.getString(mimeColumn)

                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                        // 递归扫描子目录
                        val childUri = try {
                            DocumentsContract.buildDocumentUriUsingTree(rootUri, docId)
                        } catch (e: Exception) {
                            continue
                        }
                        val childPrefix = if (prefix.isEmpty()) name else "$prefix/$name"
                        val subResults = listSafDirectoryRecursive(childUri.toString(), childPrefix)
                        results.addAll(subResults)
                    } else {
                        // 检查扩展名
                        val ext = name.substringAfterLast('.', "").lowercase()
                        if (ext in supportedExtensions) {
                            val fileUri = try {
                                DocumentsContract.buildDocumentUriUsingTree(rootUri, docId)
                            } catch (e: Exception) {
                                continue
                            }
                            results.add(mapOf(
                                "uri" to fileUri.toString(),
                                "name" to name,
                                "path" to prefix
                            ))
                        }
                    }
                }
            }
        } catch (e: Exception) {
            // 扫描失败时返回空列表
        }

        return results
    }

    /**
     * 通过 ContentResolver 把 SAF URI 文件复制到 app 私有缓存目录。
     * 返回本地文件路径，不通过 MethodChannel 传输大文件数据，
     * 避免 Android Binder 事务限制（~1MB）。
     */
    private fun cacheSafFile(uriStr: String): String? {
        val uri = Uri.parse(uriStr)

        // 创建 saf_cache 目录
        val cacheDir = File(cacheDir, "saf_cache")
        if (!cacheDir.exists()) cacheDir.mkdirs()

        // 优先通过 ContentResolver 查询真实显示名称（纯文件名，如 "三体.epub"）
        // 避免使用 uri.lastPathSegment（返回 document ID 如 "primary:Books/玄幻/三体.epub"）
        var displayName: String? = null
        try {
            contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    displayName = cursor.getString(0)
                }
            }
        } catch (_: Exception) {}

        val name = displayName ?: uri.lastPathSegment ?: "unknown"
        val safeName = name.replace(Regex("[^\\w\\-. ]"), "_")
        val cacheFile = File(cacheDir, safeName)

        // 如果缓存已存在且文件大小 > 0，直接返回
        if (cacheFile.exists() && cacheFile.length() > 0) {
            return cacheFile.absolutePath
        }

        // 通过 ContentResolver 流式复制，不加载到内存
        try {
            val inputStream = contentResolver.openInputStream(uri)
            if (inputStream != null) {
                inputStream.use { input ->
                    cacheFile.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
            } else {
                return null
            }
        } catch (e: Exception) {
            // 清理不完整的缓存文件
            if (cacheFile.exists()) cacheFile.delete()
            return null
        }

        return if (cacheFile.exists() && cacheFile.length() > 0) {
            cacheFile.absolutePath
        } else {
            null
        }
    }
}
