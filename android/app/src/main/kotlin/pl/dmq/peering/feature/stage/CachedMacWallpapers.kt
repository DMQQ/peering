package pl.dmq.peering.feature.stage

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import java.io.IOException

/** The wallpapers the Macs sent, kept on disk and decoded down to the size the stage draws them at, a few at a time in memory. */
internal class CachedMacWallpapers(private val files: WallpaperFiles) : MacWallpapers {
    private val decoded = LruCache<String, ImageBitmap>(DECODED_KEPT)

    override fun cached(hostId: String): ImageBitmap? {
        decoded.get(hostId)?.let { return it }
        val bytes = files.read(hostId) ?: return null
        return decode(bytes)?.also { decoded.put(hostId, it) }
    }

    /** Keeps what [hostId] sent. A failed write leaves the older picture, and the next connection sends another. */
    fun store(hostId: String, jpeg: ByteArray) {
        try {
            files.write(hostId, jpeg)
        } catch (failure: IOException) {
            return
        }
        decoded.remove(hostId)
    }

    private fun decode(bytes: ByteArray): ImageBitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(maxOf(bounds.outWidth, bounds.outHeight)) }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.asImageBitmap()
    }

    private companion object {
        const val DECODED_KEPT = 4
        const val LONGEST_SIDE = 1_280

        fun sampleSize(longest: Int): Int = generateSequence(1) { it * 2 }.first { longest / it <= LONGEST_SIDE || it >= 16 }
    }
}
