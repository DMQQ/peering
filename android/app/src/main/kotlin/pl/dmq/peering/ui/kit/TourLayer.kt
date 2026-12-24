package pl.dmq.peering.ui.kit

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import kotlinx.coroutines.delay
import pl.dmq.peering.session.tour.TourRun

private const val SETTLE_MS = 600L

/**
 * A first-run tour over the screen it describes: everything dims but the control of the current step. [onSeen] is
 * called only when it was read to the end or skipped, so one abandoned by the screen changing is still owed.
 */
@Composable
fun TourLayer(steps: List<Pair<Any, TourStepText>>, anchors: TourAnchors, onSeen: () -> Unit, modifier: Modifier = Modifier) {
    var run by remember { mutableStateOf<TourRun<Any>?>(null) }
    val appearing = anchors.rects.keys.toSet()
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
    val shown = run ?: return
    val hole = anchors.rects[shown.current] ?: return
    val advance = {
        run = shown.next()
        if (run == null) onSeen()
    }
    TourOverlay(hole, steps.first { it.first == shown.current }.second, shown.number, shown.count, advance, {
        run = null
        onSeen()
    }, modifier)
}
