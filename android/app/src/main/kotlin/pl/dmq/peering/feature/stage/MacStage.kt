package pl.dmq.peering.feature.stage

import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.dp
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.computer.ComputerLayout
import pl.dmq.peering.ui.kit.computer.ComputerPicture
import pl.dmq.peering.ui.kit.computer.LocalComputerFrame
import pl.dmq.peering.ui.theme.PeeringColors

/** Where the stage's Mac is on its way from a card: [source] is the card's little screen in window coordinates, [progress] 0 in the card and 1 landed. */
internal data class StageArrival(val source: Rect, val progress: Float)

/**
 * The Mac's wallpaper blurred over the whole screen with a drawn Mac on it, its screen showing the wallpaper sharp and
 * [mark] over it. A Mac that has never sent a wallpaper gets the mark alone, where the drawn Mac would be.
 */
@Composable
internal fun MacStage(
    wallpaper: ImageBitmap?,
    modifier: Modifier = Modifier,
    screenDim: Float = 0.25f,
    flash: Float = 0f,
    arrival: StageArrival? = null,
    mark: (@Composable () -> Unit)? = null,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val compact = MacStageLayout.isCompact(maxWidth.value, maxHeight.value)
        if (wallpaper == null) {
            val shift = maxWidth * (MacStageLayout.centreShare(compact) - 0.5f)
            Box(Modifier.align(Alignment.Center).offset(x = shift)) { mark?.invoke() }
            return@BoxWithConstraints
        }
        val landed = (arrival?.progress ?: 1f).coerceIn(0f, 1f)
        StageBackdrop(wallpaper, Modifier.alpha(landed))
        // Centred in what the system bars leave, so the Mac sits where the text above and below it expects.
        BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            val displayWidth = MacStageLayout.displayWidthDp(maxWidth.value, maxHeight.value, compact)
            if (displayWidth > 0f) {
                val shift = maxWidth * (MacStageLayout.centreShare(compact) - 0.5f)
                val frame = LocalComputerFrame.current
                Box(Modifier.align(Alignment.Center).offset(x = shift).travellingFrom(arrival, frame)) {
                    ComputerPicture(frame, displayWidth.dp) {
                        if (frame.hasScreen) {
                            Image(bitmap = wallpaper, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                        } else {
                            // Lets the mark be read on bright metal.
                            Box(Modifier.fillMaxSize().alpha(landed).background(PeeringColors.onInk.copy(alpha = 0.5f)))
                        }
                        Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = screenDim)))
                        Box(Modifier.fillMaxSize().background(PeeringColors.ink.copy(alpha = flash)))
                        Box(Modifier.fillMaxSize().alpha(landed), contentAlignment = Alignment.Center) { mark?.invoke() }
                    }
                }
            }
        }
    }
}

@Composable
private fun StageBackdrop(wallpaper: ImageBitmap, modifier: Modifier) {
    // Below Android 12 there is no blur, so the wallpaper is darkened a little more instead.
    val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    Box(modifier.fillMaxSize().clipToBounds()) {
        Image(
            bitmap = wallpaper,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().then(if (blurs) Modifier.blur(28.dp) else Modifier),
        )
        Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = if (blurs) 0.45f else 0.65f)))
    }
}

/** Scales and moves the drawn Mac so that its screen starts exactly on the card's, so that one Mac travels and two never cross-fade. */
@Composable
private fun Modifier.travellingFrom(arrival: StageArrival?, frame: ComputerFrame): Modifier {
    if (arrival == null) return this
    var bounds by remember { mutableStateOf<Rect?>(null) }
    return onGloballyPositioned { bounds = it.boundsInWindow() }.graphicsLayer {
        val placed = bounds ?: return@graphicsLayer
        val screen = ComputerLayout.of(frame, placed.width / ComputerLayout.of(frame, 1f).size.width).focus
        val away = 1 - arrival.progress
        val scale = 1 + (arrival.source.width / screen.width - 1) * away
        val move = (arrival.source.center - (placed.topLeft + screen.center)) * away
        transformOrigin = TransformOrigin(screen.center.x / placed.width, screen.center.y / placed.height)
        scaleX = scale
        scaleY = scale
        translationX = move.x
        translationY = move.y
    }
}
