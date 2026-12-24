package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.dock.DockAppButton
import pl.dmq.peering.feature.remote.dock.DockApps
import pl.dmq.peering.feature.remote.dock.DockCardState
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.session.screen.dock.DockItem
import pl.dmq.peering.session.screen.dock.DockKey
import pl.dmq.peering.session.screen.dock.DockLayoutStore
import pl.dmq.peering.testing.DockBridge
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.DockCollapsedShape

/** The person's dock, or null where there is no settings store, which draws the standard one. */
internal val LocalDockLayout = compositionLocalOf<DockLayoutStore?> { null }

/**
 * The dock: one row that pages sideways, a page per swipe, with a chevron at each edge it still runs on past. [control]
 * draws one of its buttons.
 */
@Composable
internal fun SessionDock(
    sheets: List<DockSheet>,
    apps: DockApps?,
    card: DockCardState,
    control: @Composable (DockButton, Modifier) -> Unit,
    onChord: (QuickAction) -> Unit,
    modifier: Modifier = Modifier,
) {
    val count = rememberUpdatedState(sheets.size)
    val state = rememberPagerState { count.value }
    DockBridge(state)
    Box(modifier.fillMaxWidth().height(ChromeMetrics.dockHeight)) {
        HorizontalPager(state, Modifier.fillMaxSize().padding(ChromeMetrics.railPadding)) { index ->
            val sheet = sheets.getOrNull(index) ?: return@HorizontalPager
            Row(Modifier.fillMaxSize()) {
                if (sheet.apps.isNotEmpty()) AppsPage(sheet, apps, card, control) else sheet.items.forEach { item ->
                    Box(Modifier.weight(1f).fillMaxHeight()) { DockCell(item, control, onChord) }
                }
            }
        }
        DockChevrons(state)
    }
}

@Composable
private fun RowScope.AppsPage(
    sheet: DockSheet,
    apps: DockApps?,
    card: DockCardState,
    control: @Composable (DockButton, Modifier) -> Unit,
) {
    sheet.apps.forEach { app ->
        Box(Modifier.weight(1f).fillMaxHeight()) { apps?.let { DockAppButton(it, app, card, Modifier.fillMaxSize()) } }
    }
    Box(Modifier.weight(1f).fillMaxHeight()) {
        control(DockButton.SOURCES, Modifier.fillMaxSize())
        // The line a Mac's Dock draws between its apps and what follows them.
        Box(Modifier.align(Alignment.CenterStart).size(1.dp, 26.dp).background(PeeringColors.ink.copy(alpha = 0.16f)))
    }
    Box(Modifier.weight(1f).fillMaxHeight()) { control(DockButton.KEYS, Modifier.fillMaxSize()) }
}

@Composable
private fun DockCell(item: DockItem<QuickAction>, control: @Composable (DockButton, Modifier) -> Unit, onChord: (QuickAction) -> Unit) {
    when (item) {
        is DockItem.Button -> control(item.button, Modifier.fillMaxSize())
        is DockItem.Custom -> {
            val shortcut = item.shortcut
            val chord = DockKey.chord(shortcut.keyCode, shortcut.modifiers)
            val action = QuickAction(shortcut.id, chord, shortcut.label, shortcut.keyCode, shortcut.modifiers.bits)
            ChordRailButton(action.chord, action.label, { onChord(action) }, Modifier.fillMaxSize())
        }
        is DockItem.AppAction -> ChordRailButton(item.action.chord, item.action.label, { onChord(item.action) }, Modifier.fillMaxSize())
    }
}

@Composable
private fun BoxScope.DockChevrons(state: PagerState) {
    val shade = listOf(Color.Black.copy(alpha = 0.22f), Color.Black.copy(alpha = 0.08f), Color.Transparent)
    if (state.canScrollBackward) {
        Box(
            Modifier.align(Alignment.CenterStart).width(38.dp).fillMaxHeight().clip(DockCollapsedShape).background(Brush.horizontalGradient(shade)),
            contentAlignment = Alignment.CenterStart,
        ) { Icon(AppIcons.chevronRight, null, Modifier.size(12.dp).scale(-1f, 1f), tint = PeeringColors.muted) }
    }
    if (state.canScrollForward) {
        Box(
            Modifier.align(Alignment.CenterEnd).width(38.dp).fillMaxHeight().clip(DockCollapsedShape).background(Brush.horizontalGradient(shade.reversed())),
            contentAlignment = Alignment.CenterEnd,
        ) { Icon(AppIcons.chevronRight, null, Modifier.size(12.dp), tint = PeeringColors.muted) }
    }
}

/** The dock's width: all but a margin of the screen. */
internal fun Modifier.dockWidth(): Modifier = fillMaxWidth(ChromeMetrics.DOCK_WIDTH_FRACTION)
