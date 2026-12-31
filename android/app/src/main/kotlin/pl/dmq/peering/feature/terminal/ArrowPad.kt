package pl.dmq.peering.feature.terminal

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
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
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.vector.ImageVector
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
import pl.dmq.peering.feature.agents.rememberReducedMotion
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.repeatingPress
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** The four arrow keys over the button this is placed in, laid out as on a keyboard. They stay up while they are pressed. */
@Composable
internal fun ArrowPad(isOpen: Boolean, onClose: () -> Unit, press: (TerminalKeySpec) -> Unit) {
    val shown = remember { MutableTransitionState(false) }
    shown.targetState = isOpen
    BackHandler(enabled = isOpen, onBack = onClose)
    if (!shown.currentState && !shown.targetState) return
    val density = LocalDensity.current
    val isStill = rememberReducedMotion()
    val place = remember(density) { with(density) { AboveButton(lift = 16.dp.roundToPx(), margin = 8.dp.roundToPx()) } }
    val origin = TransformOrigin(0.5f, 1f)
    Popup(popupPositionProvider = place) {
        AnimatedVisibility(
            shown,
            enter = fadeIn(tween(60)) + if (isStill) scaleIn(tween(0), 1f) else scaleIn(spring(dampingRatio = 0.7f, stiffness = 500f), 0.5f, origin),
            exit = fadeOut(tween(140)) + if (isStill) scaleOut(tween(0), 1f) else scaleOut(tween(140), 0.8f, origin),
        ) {
            Keys(press)
        }
    }
}

@Composable
private fun Keys(press: (TerminalKeySpec) -> Unit) {
    val (left, up, down, right) = TerminalKeySpecs.arrows
    Column(
        Modifier.sessionSurface(peeringShapes.large).padding(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Arrow(up, SessionIcons.up, press)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Arrow(left, SessionIcons.left, press)
            Arrow(down, SessionIcons.down, press)
            Arrow(right, SessionIcons.right, press)
        }
    }
}

@Composable
private fun Arrow(key: TerminalKeySpec, icon: ImageVector, press: (TerminalKeySpec) -> Unit) {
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
        Icon(icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(24.dp))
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
