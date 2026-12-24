package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import pl.dmq.peering.ui.theme.DockCollapsedShape
import pl.dmq.peering.ui.theme.DockPanelShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors

private const val COLUMNS = 5
private const val PANEL_HEIGHT_FRACTION = 0.45f
private const val WIDTH_FRACTION = 0.9f
private const val CLOSE_DRAG_DP = 40

internal class DockItem(val label: Int, val icon: ImageVector, val selected: Boolean = false, val onClick: () -> Unit)

/** What the shut dock takes, so the output above it keeps its size when a panel is drawn over it. */
internal val ShellDockHeight = 70.dp

/** The dock of both terminals: one row of buttons that pages sideways, with [panel] as the upper half of the same card. */
@Composable
internal fun ShellDock(items: List<DockItem>, panel: (@Composable () -> Unit)?, onClosePanel: () -> Unit, modifier: Modifier = Modifier) {
    val shape = if (panel == null) DockCollapsedShape else DockPanelShape
    Column(modifier.fillMaxWidth(WIDTH_FRACTION).sessionSurface(shape)) {
        if (panel != null) {
            PanelHandle(onClosePanel)
            Box(Modifier.fillMaxWidth().height((LocalConfiguration.current.screenHeightDp * PANEL_HEIGHT_FRACTION).dp)) { panel() }
            HorizontalDivider(color = Color.White.copy(alpha = 0.12f))
        }
        val pages = items.chunked(COLUMNS)
        val pager = rememberPagerState { pages.size }
        HorizontalPager(pager, Modifier.fillMaxWidth().height(ShellDockHeight)) { page ->
            Row(Modifier.padding(4.dp)) {
                pages[page].forEach { DockButton(it, Modifier.weight(1f)) }
                repeat(COLUMNS - pages[page].size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun PanelHandle(onClose: () -> Unit) {
    val label = stringResource(R.string.terminal_close_panel)
    val dragged = remember { floatArrayOf(0f) }
    Box(
        Modifier.fillMaxWidth().height(20.dp).pressable(onClose)
            .pointerInput(onClose) {
                detectVerticalDragGestures(
                    onDragStart = { dragged[0] = 0f },
                    onDragEnd = { if (dragged[0] > CLOSE_DRAG_DP.dp.toPx()) onClose() },
                ) { _, amount -> dragged[0] += amount }
            }
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(38.dp, 5.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.32f)))
    }
}

@Composable
private fun DockButton(item: DockItem, modifier: Modifier) {
    Column(
        modifier.height(62.dp).pressable(item.onClick, scale = 0.9f).clip(CircleShape)
            .background(if (item.selected) Color.White.copy(alpha = 0.17f) else Color.Transparent),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        Icon(item.icon, null, tint = PeeringColors.ink, modifier = Modifier.size(22.dp))
        Text(stringResource(item.label), color = PeeringColors.ink, fontSize = 10.sp, maxLines = 1)
    }
}
