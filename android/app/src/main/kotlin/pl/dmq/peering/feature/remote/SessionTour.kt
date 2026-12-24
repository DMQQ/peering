package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.tour.ScreenHints
import pl.dmq.peering.session.tour.TourRun
import pl.dmq.peering.session.screen.tour.TourTarget
import pl.dmq.peering.ui.kit.TourOverlay
import pl.dmq.peering.ui.kit.TourStepText
import pl.dmq.peering.ui.kit.TourAnchors

private const val SETTLE_MILLIS = 600L

/** The hint and the tour of one session: what is showing, and what is still owed. */
internal class SessionTourState(private val hints: ScreenHints?) {
    var hintShown by mutableStateOf(false)
        private set
    var run by mutableStateOf<TourRun<TourTarget>?>(null)
        private set
    val tourDue: Boolean get() = hints?.sawTour == false
    val target: TourTarget? get() = run?.current

    fun offerHint() {
        if (hints == null || hints.sawLandscapeHint) return
        hints.sawLandscapeHint = true
        hintShown = true
    }

    fun dismissHint() {
        hintShown = false
    }

    fun start(appearing: Set<TourTarget>) {
        if (run == null && tourDue) run = TourRun.start(TourTarget.entries, appearing)
    }

    fun advance() {
        val shown = run ?: return
        run = shown.next() ?: return end()
    }

    fun end() {
        hints?.sawTour = true
        run = null
    }
}

@Composable
internal fun SessionTour(state: SessionTourState, anchors: TourAnchors, ready: Boolean, landscape: Boolean) {
    LaunchedEffect(ready, landscape) { if (ready && !landscape) state.offerHint() }
    val rects by rememberUpdatedState(anchors.rects.toMap())
    LaunchedEffect(ready, state.hintShown, landscape) {
        if (!ready || state.hintShown) return@LaunchedEffect
        // The chrome has to be placed before the steps can know which controls are there.
        delay(SETTLE_MILLIS)
        state.start(rects.keys.filterIsInstance<TourTarget>().toSet())
    }
    LandscapeHint(state.hintShown, state::dismissHint)
    val run = state.run ?: return
    val target = run.current
    val hole = rects[target]
    if (hole == null) {
        LaunchedEffect(target) {
            delay(SETTLE_MILLIS)
            if (target !in rects) state.advance()
        }
        return
    }
    val step = TourStepText(stringResource(title(target)), stringResource(detail(target)))
    TourOverlay(hole, step, run.number, run.count, state::advance, state::end)
}

private fun title(target: TourTarget): Int = when (target) {
    TourTarget.PICTURE -> R.string.tour_pointer_title
    TourTarget.STICK -> R.string.tour_stick_title
    TourTarget.SCROLL -> R.string.tour_zoom_title
    TourTarget.DOCK, TourTarget.RAIL -> R.string.tour_dock_title
    TourTarget.KEYS -> R.string.tour_keys_title
}

private fun detail(target: TourTarget): Int = when (target) {
    TourTarget.PICTURE -> R.string.tour_pointer_detail
    TourTarget.STICK -> R.string.tour_stick_detail
    TourTarget.SCROLL -> R.string.tour_zoom_detail
    TourTarget.DOCK -> R.string.tour_dock_detail
    TourTarget.RAIL -> R.string.tour_rail_detail
    TourTarget.KEYS -> R.string.tour_keys_detail
}
