package pl.dmq.peering.feature.stage

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import java.io.IOException

/**
 * The wallpapers the Macs sent, kept on disk and decoded down to the size the stage draws them at, a few at a time in memory.
 * [cached] reads the disk, so call it off the main thread. One lock covers the cache, the failures and the files.
 */
internal class CachedMacWallpapers(private val files: WallpaperFiles) : MacWallpapers {
    private val decoded = LruCache<String, ImageBitmap>(DECODED_KEPT)
    private val undecodable = HashSet<String>()

    @Synchronized
    override fun cached(hostId: String): ImageBitmap? {
        decoded.get(hostId)?.let { return it }
        if (hostId in undecodable) return null
        val bytes = files.read(hostId) ?: return null
        val picture = decode(bytes)
        if (picture == null) undecodable += hostId else decoded.put(hostId, picture)
        return picture
    }

    /** Keeps what [hostId] sent when it is a picture of a sane size. A failed write leaves the older picture. */
    @Synchronized
    fun store(hostId: String, jpeg: ByteArray) {
        if (boundsOf(jpeg)?.let { WallpaperLimits.accepts(it.first, it.second) } != true) return
        try {
            files.write(hostId, jpeg)
        } catch (failure: IOException) {
            return
        }
        decoded.remove(hostId)
        undecodable.remove(hostId)
    }

    @Synchronized
    fun forget(hostId: String) {
        files.delete(hostId)
        decoded.remove(hostId)
        undecodable.remove(hostId)
    }

    private fun boundsOf(bytes: ByteArray): Pair<Int, Int>? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        return if (bounds.outWidth > 0 && bounds.outHeight > 0) bounds.outWidth to bounds.outHeight else null
    }

    private fun decode(bytes: ByteArray): ImageBitmap? {
        val (width, height) = boundsOf(bytes)?.takeIf { WallpaperLimits.accepts(it.first, it.second) } ?: return null
        val options = BitmapFactory.Options().apply { inSampleSize = WallpaperLimits.sampleSize(maxOf(width, height)) }
        return try {
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.asImageBitmap()
        } catch (exhausted: OutOfMemoryError) {
            null
        }
    }

    private companion object {
        const val DECODED_KEPT = 4
    }
}
