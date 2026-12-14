package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import pl.dmq.peering.testing.DockBridge
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.DockCollapsedShape

/**
 * The dock: one row of equal buttons that pages sideways, one page per swipe. The next page's first button shows at
 * the edge and the edge with more behind it fades, so the row reads as scrollable. [control] draws one of the dock's controls.
 */
@Composable
fun SessionDock(
    profile: ApplicationProfile?,
    control: @Composable (DockControl, Modifier) -> Unit,
    onChord: (QuickAction) -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier.fillMaxWidth()) {
        // A lone page fills the width; with more, the peek takes a strip of it, so the columns are counted without it.
        val perPage = DockPaging.perPage((maxWidth - ChromeMetrics.railPadding * 2 - DockPeek).value, ChromeMetrics.dockSlotMinWidth.value)
        val groups = remember(profile, perPage) { DockGroups.of(profile, perPage) }
        val paging = remember(groups, perPage) { DockPaging.layout(groups, perPage) }
        val applicationId = groups.firstOrNull { it.id.startsWith(DockGroups.APP_PREFIX) }?.id
        val state = rememberDockPagerState(paging, applicationId)
        DockBridge(state)
        DockNudgeOnce(state, LocalDockNudge.current)
        Box(Modifier.fillMaxWidth().sessionSurface(DockCollapsedShape).blockTouches().padding(ChromeMetrics.railPadding)) {
            DockPager(paging, state, control, onChord, perPage)
        }
    }
}
