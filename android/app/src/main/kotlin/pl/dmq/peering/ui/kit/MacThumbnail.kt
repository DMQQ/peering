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
import pl.dmq.peering.feature.stage.LocalMacWallpapers
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.computer.ComputerPicture
import pl.dmq.peering.ui.kit.computer.computerFrameOf

/** The wallpaper [hostId] last sent, read off the main thread; null until then and for a computer that never sent one. */
@Composable
internal fun rememberMacWallpaper(hostId: String): ImageBitmap? {
    val wallpapers = LocalMacWallpapers.current
    val picture by produceState<ImageBitmap?>(null, wallpapers, hostId) {
        wallpapers.pictures(hostId).collect { value = it }
    }
    return picture
}

internal fun greyscale(): ColorFilter = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

/** A host as the small computer it is, showing its own wallpaper; an unreachable one is dimmed to grey (MacThumbnail.swift). */
@Composable
internal fun MacThumbnail(hostId: String, offline: Boolean, displayWidth: Dp, modifier: Modifier = Modifier, frame: ComputerFrame = computerFrameOf(hostId)) {
    val wallpaper = rememberMacWallpaper(hostId)
    val dimmed = Modifier.alpha(if (offline) 0.45f else 1f)
    // The MacBook's black lid stays black over the card; the others are bright metal and dim as a whole.
    val isMacBook = frame == ComputerFrame.MacBook
    ComputerPicture(frame, displayWidth, if (isMacBook) modifier else modifier.then(dimmed), shadowed = false) {
        if (!frame.hasScreen) return@ComputerPicture
        Box(Modifier.fillMaxSize().then(if (isMacBook) dimmed else Modifier)) {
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
