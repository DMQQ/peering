package pl.dmq.peering.feature.stage

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.ImageBitmap

/** The picture of a Mac's desktop as it last sent it, which the loaders draw. A Mac that never sent one has none and gets the dark stage. */
fun interface MacWallpapers {
    fun cached(hostId: String): ImageBitmap?
}

/** Until the wallpaper is carried in the handshake and cached per Mac, every Mac gets the dark stage. */
internal object NoWallpapers : MacWallpapers {
    override fun cached(hostId: String): ImageBitmap? = null
}

internal val LocalMacWallpapers = compositionLocalOf<MacWallpapers> { NoWallpapers }
