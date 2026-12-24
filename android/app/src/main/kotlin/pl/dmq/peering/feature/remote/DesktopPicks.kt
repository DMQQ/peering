package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.wire.SpaceDisplay
import pl.dmq.peering.wire.SpaceInfo

/** The desktop taps still waiting on the computer. */
internal class DesktopPicks(
    val pending: PendingDesktop?,
    /** Asks for a desktop that is not already the current one. */
    val switch: (SpaceDisplay, Int) -> Unit,
    /** The same, and reports the pick once the computer is there, so the change is seen to finish. */
    val show: (SpaceDisplay, Int) -> Unit,
)

@Composable
internal fun rememberDesktopPicks(spaces: SpaceInfo?, presenter: SourcesPresenter, onShown: () -> Unit): DesktopPicks {
    var pending by remember { mutableStateOf<PendingDesktop?>(null) }
    var awaited by remember { mutableStateOf<PendingDesktop?>(null) }
    val latest by rememberUpdatedState(spaces)
    val shown by rememberUpdatedState(onShown)
    PendingDesktopTimeout(pending) { pending = null }
    // Any answer from the computer counts: a list still on the desktop left is a refused switch.
    LaunchedEffect(spaces?.displays?.map { it.current }) { pending = null }
    LaunchedEffect(awaited) {
        val target = awaited ?: return@LaunchedEffect
        withTimeoutOrNull(FOLLOW_MILLIS) { snapshotFlow { latest?.display(target.display)?.current }.first { it == target.index } }
        awaited = null
        shown()
    }
    val switch = { display: SpaceDisplay, index: Int ->
        if (!desktopIsCurrent(display, index, pending)) {
            pending = PendingDesktop(display.displayId, index)
            presenter.switchToDesktop(display.displayId, index)
        }
    }
    return DesktopPicks(pending, switch) { display, index ->
        switch(display, index)
        awaited = PendingDesktop(display.displayId, index)
    }
}

/** A computer that never reaches the desktop asked for lets go after this. */
private const val FOLLOW_MILLIS = 3_000L
