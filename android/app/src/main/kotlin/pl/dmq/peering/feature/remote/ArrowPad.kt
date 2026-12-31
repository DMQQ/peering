package pl.dmq.peering.feature.remote

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.rememberMotionDistances
import pl.dmq.peering.ui.kit.repeatingPress
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** Where the pad stands against its button, clear of the bar or rail the button is in. */
internal enum class ArrowPadSide { OVER_KEY_ROW, OVER_DOCK, BESIDE_RAIL }

/** The four arrow keys by the button this is placed in, laid out as on a keyboard. They stay up while they are pressed. */
@Composable
internal fun ArrowPad(isOpen: Boolean, side: ArrowPadSide, onClose: () -> Unit, press: (ArrowKey) -> Unit) {
    val shown = remember { MutableTransitionState(false) }
    shown.targetState = isOpen
    BackHandler(enabled = isOpen, onBack = onClose)
    if (!shown.currentState && !shown.targetState) return
    val density = LocalDensity.current
    val place = remember(density, side) {
        with(density) {
            when (side) {
                ArrowPadSide.OVER_KEY_ROW -> AboveButton(lift = 16.dp.roundToPx(), margin = 8.dp.roundToPx())
                ArrowPadSide.OVER_DOCK -> AboveButton(lift = 10.dp.roundToPx(), margin = 8.dp.roundToPx())
                ArrowPadSide.BESIDE_RAIL -> BesideButton(gap = 10.dp.roundToPx(), margin = 8.dp.roundToPx())
            }
        }
    }
    Popup(popupPositionProvider = place) {
        AnimatedVisibility(
            shown,
            enter = Motion.enterRising(rememberMotionDistances().risePx),
            exit = Motion.leave,
        ) {
            Keys(press)
        }
    }
}

@Composable
private fun Keys(press: (ArrowKey) -> Unit) {
    Column(
        Modifier.sessionSurface(peeringShapes.large).padding(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Arrow(ArrowKey.UP, press)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Arrow(ArrowKey.LEFT, press)
            Arrow(ArrowKey.DOWN, press)
            Arrow(ArrowKey.RIGHT, press)
        }
    }
}

@Composable
private fun Arrow(key: ArrowKey, press: (ArrowKey) -> Unit) {
    var isHeld by remember { mutableStateOf(false) }
    val name = stringResource(key.label)
    Box(
        Modifier
            .size(58.dp, 50.dp)
            .clip(peeringShapes.extraSmall)
            .background(PeeringColors.ink.copy(alpha = if (isHeld) 0.24f else 0.1f))
            .repeatingPress(onHeld = { isHeld = it }) { press(key) }
            .semantics { contentDescription = name },
        contentAlignment = Alignment.Center,
    ) {
        Icon(key.icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(24.dp))
    }
}

/** Centred over the button, moved only as far as keeps it on screen. */
private class AboveButton(private val lift: Int, private val margin: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val furthest = (windowSize.width - margin - popupContentSize.width).coerceAtLeast(margin)
        val x = (anchorBounds.center.x - popupContentSize.width / 2).coerceIn(margin, furthest)
        return IntOffset(x, anchorBounds.top - lift - popupContentSize.height)
    }
}

/** To the left of a rail on the right, moved only as far as keeps it on screen. */
private class BesideButton(private val gap: Int, private val margin: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val furthest = (windowSize.height - margin - popupContentSize.height).coerceAtLeast(margin)
        val y = (anchorBounds.center.y - popupContentSize.height / 2).coerceIn(margin, furthest)
        return IntOffset(anchorBounds.left - gap - popupContentSize.width, y)
    }
}
