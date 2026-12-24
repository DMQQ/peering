package pl.dmq.peering.feature.stage

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.toRect
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.lerp
import kotlin.math.roundToInt
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * The tapped card opens into the connecting screen: its edges travel to the screen's, its words fade, and its Mac flies
 * to the middle (see [MacStage]). Going back runs the same way. It is drawn over everything and leaves once it has
 * arrived, over a connecting screen that looks the same. [card] is the card without its Mac, which is this one's to draw.
 */
@Composable
internal fun MacGrowFromCard(lift: Lift, wallpaper: ImageBitmap?, onDone: () -> Unit, card: @Composable () -> Unit) {
    val progress = remember(lift) { Animatable(if (lift.returning) 1f else 0f) }
    val fade = remember(lift) { Animatable(1f) }
    var origin by remember { mutableStateOf<Offset?>(null) }
    LaunchedEffect(lift) {
        if (lift.returning) {
            progress.animateTo(0f, tween(RETURN_MS))
        } else {
            progress.animateTo(1f, spring(dampingRatio = 0.9f, stiffness = TRAVEL_STIFFNESS))
            fade.animateTo(0f, tween(HAND_OVER_MS))
        }
        onDone()
    }
    Box(Modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInWindow() }.alpha(fade.value)) {
        val from = origin?.let { lift.card.translate(-it) } ?: return@Box
        val shown = progress.value.coerceIn(0f, 1f)
        Box(
            Modifier.fillMaxSize().drawWithContent {
                val full = size.toRect()
                val at = progress.value
                // Round the whole way, and only square once it fills the screen.
                val corner = if (at >= 1f) 0f else lerp(26.dp.toPx(), 48.dp.toPx(), at.coerceIn(0f, 1f))
                val shape = RoundRect(
                    lerp(from.left, full.left, at), lerp(from.top, full.top, at),
                    lerp(from.right, full.right, at), lerp(from.bottom, full.bottom, at),
                    CornerRadius(corner),
                )
                clipPath(Path().apply { addRoundRect(shape) }) { this@drawWithContent.drawContent() }
            },
        ) {
            Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = shown)))
            with(LocalDensity.current) {
                Box(Modifier.offset { IntOffset(from.left.roundToInt(), from.top.roundToInt()) }.size(from.width.toDp(), from.height.toDp()).alpha(1f - shown)) { card() }
            }
            MacStage(wallpaper, screenDim = 0.3f * shown, arrival = StageArrival(lift.screen, progress.value))
        }
    }
}

private const val RETURN_MS = 450
private const val HAND_OVER_MS = 120

/** Half a second to settle. */
private const val TRAVEL_STIFFNESS = 158f
