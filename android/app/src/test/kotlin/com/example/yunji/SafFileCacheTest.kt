package com.example.yunji

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING

class SafFileCacheTest {
    @get:Rule val folder = TemporaryFolder()
    private val version = 1_700_000_000_000L

    private fun cache(root: File) = SafFileCache(root) { from, to ->
        Files.move(from.toPath(), to.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    }

    @Test fun sameNameAndByteLengthNeverShareCacheAcrossDocuments() {
        val root = folder.newFolder()
        File(root, "旧书.epub").writeText("bad")
        val cache = cache(root)
        val metadata = { SafMetadata("旧书.epub", 3, version) }
        val first = cache.resolve("content://a/tree/root/document/1", null, metadata) { "one".byteInputStream() }
        val second = cache.resolve("content://a/tree/root/document/2", null, metadata) { "two".byteInputStream() }
        val third = cache.resolve("content://b/tree/root/document/1", null, metadata) { "six".byteInputStream() }
        assertEquals("旧书.epub", first.name)
        assertEquals(3, setOf(first, second, third).size)
        assertEquals(listOf("one", "two", "six"), listOf(first, second, third).map { it.readText() })
    }

    @Test fun unchangedVersionHitsCacheAndSameLengthUpdateReplacesIt() {
        val cache = cache(folder.newFolder())
        var stamp = version
        val metadata = { SafMetadata("file.epub", 3, stamp) }
        val uri = "content://provider/doc/1"
        val original = cache.resolve(uri, null, metadata) { "one".byteInputStream() }
        val hit = cache.resolve(uri, null, metadata) { error("Unchanged document should not be reopened") }
        assertEquals(original, hit)
        stamp += 2_000
        val changed = cache.resolve(uri, null, metadata) { "two".byteInputStream() }
        assertEquals(original, changed)
        assertEquals("two", changed.readText())
    }

    @Test fun absentVersionReopensAndEmptyDocumentIsPublished() {
        val cache = cache(folder.newFolder())
        val metadata = { SafMetadata(null, null, null) }
        val uri = "content://provider/doc/1"
        val original = cache.resolve(uri, "../书.txt", metadata) { "one".byteInputStream() }
        val refreshed = cache.resolve(uri, "../书.txt", metadata) { byteArrayOf().inputStream() }
        assertEquals(original, refreshed)
        assertEquals("txt", refreshed.extension)
        assertArrayEquals(byteArrayOf(), refreshed.readBytes())
    }

    @Test fun failedRefreshLeavesPreviousCompleteFileAndRemovesTemporaryFile() {
        val cache = cache(folder.newFolder())
        val uri = "content://provider/doc/1"
        var stamp = version
        val metadata = { SafMetadata("file.pdf", 3, stamp) }
        val original = cache.resolve(uri, null, metadata) { "old".byteInputStream() }
        stamp += 2_000
        val failure = assertThrows(IOException::class.java) {
            cache.resolve(uri, null, metadata) {
                object : InputStream() {
                    var reads = 0
                    override fun read(): Int {
                        if (reads++ == 0) return 'X'.code
                        throw IOException("Interrupted copy")
                    }
                }
            }
        }
        assertEquals("Interrupted copy", failure.message)
        assertEquals("old", original.readText())
        assertEquals(listOf(original), original.parentFile!!.listFiles()!!.toList())
    }

    @Test fun metadataChangeMidCopyDoesNotPublish() {
        val root = folder.newFolder()
        val cache = cache(root)
        var calls = 0
        val uri = "content://provider/doc/1"
        val failure = assertThrows(IOException::class.java) {
            cache.resolve(uri, null, { SafMetadata("file.pdf", 3, version + calls++) }) {
                "new".byteInputStream()
            }
        }
        assertTrue(failure.message!!.contains("metadata changed"))
        assertTrue(root.walkTopDown().none { it.isFile })
    }
}
