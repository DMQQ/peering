package pl.dmq.peering.feature.stage

import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.MacDrawing
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * The Mac's wallpaper blurred over the whole screen with a drawn Mac in the middle, its screen showing the wallpaper
 * sharp and [mark] over it. Nothing is drawn for a Mac that has never sent a wallpaper.
 */
@Composable
internal fun MacStage(
    wallpaper: ImageBitmap?,
    modifier: Modifier = Modifier,
    screenDim: Float = 0.25f,
    flash: Float = 0f,
    topReserve: Float = MacStageLayout.TEXT_TOP_DP,
    bottomReserve: Float = MacStageLayout.TEXT_BOTTOM_DP,
    mark: @Composable () -> Unit,
) {
    if (wallpaper == null) return
    BoxWithConstraints(modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().clipToBounds()) {
            // Below Android 12 there is no blur, so the wallpaper is darkened a little more instead.
            Image(
                bitmap = wallpaper,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().then(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Modifier.blur(BLUR_RADIUS) else Modifier),
            )
            Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 0.45f else 0.65f)))
        }
        // Centred in what the system bars leave, so the Mac sits where the text above and below it expects.
        Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val displayWidth = MacStageLayout.displayWidthDp(maxWidth.value, maxHeight.value, topReserve, bottomReserve)
                if (displayWidth > 0f) {
                    Box(Modifier.align(Alignment.Center)) {
                        MacDrawing(displayWidth = displayWidth.dp) {
                            Image(bitmap = wallpaper, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                            Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = screenDim)))
                            Box(Modifier.fillMaxSize().background(PeeringColors.ink.copy(alpha = flash)))
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { mark() }
                        }
                    }
                }
            }
        }
    }
}

private val BLUR_RADIUS = 28.dp
