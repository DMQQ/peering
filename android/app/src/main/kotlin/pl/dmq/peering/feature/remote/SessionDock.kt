package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import pl.dmq.peering.feature.remote.dock.DockAppButton
import pl.dmq.peering.feature.remote.dock.LocalDockApps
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
        val perPage = DockPaging.columns((maxWidth - ChromeMetrics.railPadding * 2 - DockPeek).value, ChromeMetrics.dockSlotMinWidth.value)
        val dockApps = LocalDockApps.current
        val apps = dockApps?.apps(perPage - APPS_PAGE_BUTTONS).orEmpty()
        val groups = remember(profile, perPage, apps) { DockGroups.of(profile, perPage, apps = apps) }
        val paging = remember(groups, perPage) { DockPaging.layout(groups, perPage) }
        val applicationId = groups.firstOrNull { it.id.startsWith(DockGroups.APP_PREFIX) }?.id
        val state = rememberDockPagerState(paging, applicationId)
        DockBridge(state)
        DockNudgeOnce(state, LocalDockNudge.current)
        Box(Modifier.fillMaxWidth().sessionSurface(DockCollapsedShape).blockTouches().padding(ChromeMetrics.railPadding)) {
            DockPager(paging, state, control, { app, modifier -> dockApps?.let { DockAppButton(it, app, modifier) } }, onChord, perPage)
        }
    }
}

/** The Apps and Keyboard buttons that close the page of apps, so the apps have the rest of it. */
private const val APPS_PAGE_BUTTONS = 2

/** The dock's width: most of the screen on a phone, and no wider than [ChromeMetrics.dockMaxWidth] on a tablet. The cap goes first, since a fill set before it would win. */
internal fun Modifier.dockWidth(): Modifier = widthIn(max = ChromeMetrics.dockMaxWidth).fillMaxWidth(ChromeMetrics.DOCK_WIDTH_FRACTION)
