package pl.dmq.peering.feature.stage

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WallpaperFilesTest {
    private val directory: File = Files.createTempDirectory("wallpapers").toFile().also { it.deleteOnExit() }

    @Test
    fun aMacsWallpaperIsKeptPerHostAndReplacedByTheNextOne() {
        val files = WallpaperFiles(directory)
        files.write("host-a", byteArrayOf(1, 2, 3))
        files.write("host-b", byteArrayOf(9))
        files.write("host-a", byteArrayOf(4, 5))

        assertArrayEquals(byteArrayOf(4, 5), files.read("host-a"))
        assertArrayEquals(byteArrayOf(9), files.read("host-b"))
        assertNull(files.read("host-c"))
    }

    @Test
    fun anEmptyOrOversizedPictureIsNotKept() {
        val files = WallpaperFiles(directory, maxBytes = 4)

        files.write("host", ByteArray(0))
        files.write("host", ByteArray(5))

        assertNull(files.read("host"))
    }

    @Test
    fun theOldestPictureGoesFirstWhenTheCacheIsFull() {
        val files = WallpaperFiles(directory, maxFiles = 2)
        files.write("one", byteArrayOf(1))
        directory.listFiles()!!.forEach { it.setLastModified(1_000) }
        files.write("two", byteArrayOf(2))
        files.write("three", byteArrayOf(3))

        assertNull(files.read("one"))
        assertArrayEquals(byteArrayOf(3), files.read("three"))
        assertEquals(2, directory.listFiles()!!.size)
    }

    @Test
    fun aHostIdWithPathCharactersCannotEscapeTheDirectory() {
        val files = WallpaperFiles(directory)
        files.write("../../escape", byteArrayOf(1))

        assertEquals(1, directory.listFiles()!!.size)
        assertArrayEquals(byteArrayOf(1), files.read("../../escape"))
    }
}
