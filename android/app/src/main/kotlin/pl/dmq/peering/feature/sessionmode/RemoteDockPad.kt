package pl.dmq.peering.feature.sessionmode

import android.view.OrientationEventListener
import android.view.View
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

private val PadShape = peeringShapes.large

/** The trackpad: an outlined field of dots that answers the fingers, with nothing else on it. */
@Composable
fun RemoteDockPad(
    gestures: TrackpadGestures,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current.density.toDouble()
    var touch by remember { mutableStateOf<Offset?>(null) }
    var tap by remember { mutableStateOf<DotTap?>(null) }
    var taps by remember { mutableIntStateOf(0) }
    gestures.onTapped = { x, y -> tap = DotTap(Offset((x * density).toFloat(), (y * density).toFloat()), ++taps) }
    FollowOrientation(gestures)
    DisposableEffect(gestures) { onDispose(gestures::cancel) }
    val haptics = LocalHapticFeedback.current
    Box(modifier.clip(PadShape).border(1.dp, PeeringColors.ink.copy(alpha = 0.14f), PadShape)) {
        DotField(
            touch,
            tap,
            Modifier
                .fillMaxSize()
                .onSizeChanged { gestures.resize(it.width / density, it.height / density) }
                .padGestures(gestures, { haptics.performHapticFeedback(HapticFeedbackType.LongPress) }) { at ->
                    touch = at?.let { Offset(it.first.toFloat(), it.second.toFloat()) }
                },
        )
    }
}

/** The screen stays upright when the phone is turned past where it rotates, so without this every gesture ran backwards. */
@Composable
private fun FollowOrientation(gestures: TrackpadGestures) {
    val view = LocalView.current
    DisposableEffect(view, gestures) {
        val listener = object : OrientationEventListener(view.context) {
            override fun onOrientationChanged(degrees: Int) {
                val device = TrackpadOrientation.deviceQuarterTurns(degrees) ?: return
                gestures.orientation = TrackpadOrientation.of(device, view.screenQuarterTurns())
            }
        }
        if (listener.canDetectOrientation()) listener.enable()
        onDispose(listener::disable)
    }
}

/** Surface.ROTATION_90 is the screen turned with its top to the left, which is one counterclockwise quarter turn. */
private fun View.screenQuarterTurns(): Int = display?.rotation ?: 0
