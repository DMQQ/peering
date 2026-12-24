package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.StickMouseShape
import pl.dmq.peering.wire.MouseButton

/** The other thumb's mouse while the stick is up: two buttons that stay down while held, and a wheel between them. */
@Composable
internal fun StickMouse(onPress: (MouseButton, Boolean) -> Unit, onScroll: (Int) -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.size(StickMouseSize.width, StickMouseSize.height).sessionSurface(StickMouseShape).clip(StickMouseShape)) {
        Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(1.dp)) {
            MouseHalf(stringResource(R.string.session_left_click), Modifier.weight(1f)) { onPress(MouseButton.LEFT, it) }
            MouseHalf(stringResource(R.string.session_right_click), Modifier.weight(1f)) { onPress(MouseButton.RIGHT, it) }
        }
        Box(Modifier.align(Alignment.Center).width(1.dp).fillMaxHeight().background(Color.White.copy(alpha = 0.18f)))
        MouseWheel(onScroll, Modifier.align(Alignment.TopCenter).padding(top = 16.dp))
    }
}

internal object StickMouseSize {
    val width = 108.dp
    val height = 86.dp
}

@Composable
private fun MouseHalf(label: String, modifier: Modifier, onHeld: (Boolean) -> Unit) {
    var held by remember { mutableStateOf(false) }
    val changed by rememberUpdatedState(onHeld)
    val haptics = LocalHapticFeedback.current
    Box(
        modifier
            .fillMaxHeight()
            .background(Color.White.copy(alpha = if (held) 0.22f else 0f))
            .semantics {
                contentDescription = label
                onClick {
                    changed(true)
                    changed(false)
                    true
                }
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown().consume()
                    held = true
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    changed(true)
                    // Released on a cancelled touch too, so a button is never left down on the computer.
                    try {
                        waitForUpOrCancellation()
                    } finally {
                        held = false
                        changed(false)
                    }
                }
            },
    )
}

@Composable
private fun MouseWheel(onScroll: (Int) -> Unit, modifier: Modifier) {
    var scrolling by remember { mutableStateOf(false) }
    var travel by remember { mutableFloatStateOf(0f) }
    val scroll by rememberUpdatedState(onScroll)
    val haptics = LocalHapticFeedback.current
    val density = LocalDensity.current.density
    val scale by animateFloatAsState(if (scrolling) 1.3f else 1f, Motion.fast(), label = "wheel")
    val label = stringResource(R.string.session_scroll_computer)
    Box(
        modifier
            .size(20.dp, 48.dp)
            .scale(scale)
            .clip(PillShape)
            .background(Color.Black.copy(alpha = 0.55f))
            .border(1.dp, if (scrolling) PeeringColors.accent else Color.White.copy(alpha = 0.3f), PillShape)
            .semantics { contentDescription = label }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    down.consume()
                    scrolling = true
                    travel = 0f
                    var sent = 0
                    try {
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id }?.takeIf { it.pressed } ?: break
                            travel += change.positionChange().y / density
                            change.consume()
                            val notches = (travel / NOTCH_DP).toInt()
                            if (notches != sent) {
                                scroll(notches - sent)
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                sent = notches
                            }
                        }
                    } finally {
                        scrolling = false
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        // The ridges roll with the finger, as the rim of a real wheel does.
        Column(Modifier.offset(y = (travel % RIDGE_GAP_DP).dp), verticalArrangement = Arrangement.spacedBy((RIDGE_GAP_DP - 2).dp)) {
            repeat(RIDGES) {
                Box(Modifier.width(10.dp).height(2.dp).clip(PillShape).background(Color.White.copy(alpha = if (scrolling) 0.9f else 0.55f)))
            }
        }
    }
}

private const val NOTCH_DP = 12f
private const val RIDGE_GAP_DP = 8f
private const val RIDGES = 8
