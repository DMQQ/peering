package pl.dmq.peering.feature.stage

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.ImageBitmap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn

/** The picture of a Mac's desktop as it last sent it, which the loaders draw. A Mac that never sent one has none and gets the dark stage. */
fun interface MacWallpapers {
    fun cached(hostId: String): ImageBitmap?

    /** What [hostId] looks like now and after every picture it sends. Read off the main thread. */
    fun pictures(hostId: String): Flow<ImageBitmap?> = flow { emit(cached(hostId)) }.flowOn(Dispatchers.IO)
}

/** The stage before the app provides the cache: every Mac gets the dark stage. */
internal object NoWallpapers : MacWallpapers {
    override fun cached(hostId: String): ImageBitmap? = null
}

internal val LocalMacWallpapers = compositionLocalOf<MacWallpapers> { NoWallpapers }
