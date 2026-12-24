package pl.dmq.peering.ui.kit

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import pl.dmq.peering.feature.stage.LocalMacWallpapers

/** The wallpaper [hostId] last sent, read off the main thread; null until then and for a computer that never sent one. */
@Composable
internal fun rememberMacWallpaper(hostId: String): ImageBitmap? {
    val wallpapers = LocalMacWallpapers.current
    val picture by produceState<ImageBitmap?>(null, wallpapers, hostId) {
        value = withContext(Dispatchers.IO) { wallpapers.cached(hostId) }
    }
    return picture
}

internal fun greyscale(): ColorFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

/** A computer as a small MacBook showing its own wallpaper; an unreachable one is dimmed to grey (MacThumbnail.swift). */
@Composable
internal fun MacThumbnail(hostId: String, offline: Boolean, displayWidth: Dp, modifier: Modifier = Modifier) {
    val wallpaper = rememberMacWallpaper(hostId)
    MacDrawing(displayWidth, modifier, shadowed = false) {
        Box(Modifier.fillMaxSize().alpha(if (offline) 0.45f else 1f)) {
            Crossfade(wallpaper, animationSpec = tween(200), label = "thumbnail") { picture ->
                if (picture != null) {
                    Image(picture, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop, colorFilter = if (offline) greyscale() else null)
                } else {
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.12f), Color.White.copy(alpha = 0.04f)))))
                }
            }
        }
    }
}
