package com.example.yunji

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.security.MessageDigest

internal data class SafMetadata(val displayName: String?, val size: Long?, val modified: Long?)

/** Called on the serial SAF cache executor, not the platform thread. */
internal class SafFileCache(
    private val root: File,
    private val publish: (File, File) -> Unit
) {
    fun resolve(
        uri: String,
        fallbackName: String?,
        metadata: () -> SafMetadata,
        open: () -> InputStream
    ): File {
        val before = metadata()
        val dir = File(root, digest(uri))
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("Cannot create SAF cache directory")
        val target = File(dir, safeName(before.displayName ?: fallbackName.orEmpty()))
        if (before.modified != null && target.isFile && target.lastModified() == before.modified &&
            (before.size == null || target.length() == before.size)
        ) {
            return target
        }

        val temp = File.createTempFile("saf-", ".tmp", dir)
        try {
            val bytes = open().use { input ->
                FileOutputStream(temp).use { output ->
                    val count = input.copyTo(output)
                    if (before.size != null && count != before.size) {
                        throw IOException("Document length changed during SAF copy")
                    }
                    output.fd.sync()
                    count
                }
            }
            if (before.modified != null || before.size != null) {
                val after = metadata()
                if (before != after || (after.size != null && after.size != bytes)) {
                    throw IOException("Document metadata changed during SAF copy")
                }
            }
            // No provider version: keep the atomically copied file for consumers, but do not reuse it
            // on a later resolve. If the filesystem cannot store the provider timestamp exactly,
            // the next call also copies again instead of treating an unverifiable file as fresh.
            if (!temp.setLastModified(before.modified ?: 0L)) {
                throw IOException("Cannot record SAF cache version")
            }
            publish(temp, target)
            return target
        } finally {
            temp.delete()
        }
    }

    private fun digest(uri: String): String = MessageDigest.getInstance("SHA-256")
        .digest(uri.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private fun safeName(name: String): String {
        val cleaned = name.replace(Regex("[^\\p{L}\\p{M}\\p{N}._ -]"), "_")
        val dot = cleaned.lastIndexOf('.')
        val extension = cleaned.substringAfterLast('.', "")
        val hasExtension = dot >= 0 && extension.matches(Regex("[A-Za-z0-9]{1,12}"))
        val stem = (if (hasExtension) cleaned.substring(0, dot) else cleaned)
            .take(60).trim(' ', '.').ifEmpty { "document" }
        return if (hasExtension) "$stem.$extension" else stem
    }
}
