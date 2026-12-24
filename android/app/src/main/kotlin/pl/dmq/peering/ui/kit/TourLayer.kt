package pl.dmq.peering.ui.kit

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.session.tour.TourRun
import pl.dmq.peering.ui.theme.PeeringColors

private const val SETTLE_MS = 600L

/**
 * A first-run tour over the screen it describes: everything dims but the control of the current step. [onSeen] is
 * called only when it was read to the end or skipped, so one abandoned by the screen changing is still owed.
 */
@Composable
fun TourLayer(steps: List<Pair<Any, TourStepText>>, anchors: ConnectTourAnchors, onSeen: () -> Unit, modifier: Modifier = Modifier) {
    var run by remember { mutableStateOf<TourRun<Any>?>(null) }
    var origin by remember { mutableStateOf(Offset.Zero) }
    val appearing = anchors.bounds.keys.toSet()
    LaunchedEffect(appearing) {
        val current = run
        if (current != null) {
            run = current.skippingMissing(appearing)
        } else {
            // The screen's arrival fade has to finish, or the ring is drawn round nothing.
            delay(SETTLE_MS)
            run = TourRun.start(steps.map { it.first }, appearing)
        }
    }
    Box(modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInRoot() }) {
        val shown = run ?: return@Box
        val hole = anchors.bounds[shown.current]?.translate(-origin) ?: return@Box
        val text = steps.first { it.first == shown.current }.second
        val advance = {
            run = shown.next()
            if (run == null) onSeen()
        }
        Spotlight(hole, advance)
        TourCallout(hole.top, hole.bottom) {
            TourCard(text, shown.number, shown.count, onNext = advance, onSkip = {
                run = null
                onSeen()
            })
        }
    }
}

@Composable
private fun Spotlight(hole: Rect, onTap: () -> Unit) {
    Canvas(Modifier.fillMaxSize().pointerInput(onTap) { detectTapGestures { onTap() } }) {
        val ring = hole.inflate(6.dp.toPx())
        val corner = CornerRadius(18.dp.toPx())
        val dim = Path().apply {
            fillType = PathFillType.EvenOdd
            addRect(Rect(Offset.Zero, size))
            addRoundRect(RoundRect(ring, corner))
        }
        drawPath(dim, PeeringColors.backdrop.copy(alpha = 0.84f))
        drawRoundRect(PeeringColors.ink, ring.topLeft, ring.size, corner, style = Stroke(2.dp.toPx()))
    }
}
