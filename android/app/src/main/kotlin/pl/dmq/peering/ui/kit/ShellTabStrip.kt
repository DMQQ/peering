package pl.dmq.peering.ui.kit

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import pl.dmq.peering.ui.theme.TrackShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max
import androidx.compose.ui.unit.sp

/** One shell in the strip. [mark] is its state glyph, 14 wide, and [nameColour] may carry that state too. */
class ShellTab(val id: String, val name: String, val nameColour: Color, val mark: @Composable () -> Unit)

private val minimumTab = 116.dp

/**
 * The open shells on one track, as the phone draws them: equal tabs that share the width until there are too many,
 * the selected one filled and carrying the cross. Holding a tab opens [menu]; [closeLabel] names the cross.
 */
@Composable
fun ShellTabStrip(
    tabs: List<ShellTab>,
    selectedID: String?,
    onSelect: (String) -> Unit,
    onClose: (String) -> Unit,
    closeLabel: @Composable (String) -> String,
    modifier: Modifier = Modifier,
    onDoubleTap: ((String) -> Unit)? = null,
    menu: @Composable (id: String, expanded: Boolean, dismiss: () -> Unit) -> Unit,
) {
    val state = rememberLazyListState()
    val selected = tabs.indexOfFirst { it.id == selectedID }
    BoxWithConstraints(modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp).clip(TrackShape).background(Color.White.copy(alpha = 0.07f))) {
        val width = max(minimumTab, maxWidth / tabs.size.coerceAtLeast(1))
        val centring = with(androidx.compose.ui.platform.LocalDensity.current) { ((maxWidth - width) / 2).roundToPx() }
        LaunchedEffect(selected, tabs.size, centring) {
            if (selected >= 0) state.animateScrollToItem(selected, -centring)
        }
        LazyRow(state = state, horizontalArrangement = Arrangement.Start) {
            itemsIndexed(tabs, key = { _, tab -> tab.id }) { index, tab ->
                Box(Modifier.width(width)) {
                    var open by remember { mutableStateOf(false) }
                    TabFace(tab, index == selected, onSelect, onClose, closeLabel(tab.name), { open = true }, onDoubleTap)
                    if (index > 0 && index != selected && index - 1 != selected) {
                        Box(Modifier.align(Alignment.CenterStart).size(1.dp, 16.dp).background(Color.White.copy(alpha = 0.14f)))
                    }
                    menu(tab.id, open) { open = false }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TabFace(
    tab: ShellTab,
    selected: Boolean,
    onSelect: (String) -> Unit,
    onClose: (String) -> Unit,
    closeLabel: String,
    onHold: () -> Unit,
    onDoubleTap: ((String) -> Unit)?,
) {
    Box(
        Modifier.fillMaxWidth().height(32.dp).clip(TrackShape)
            .background(if (selected) Color.White.copy(alpha = 0.17f) else Color.Transparent)
            .combinedClickable(onClick = { onSelect(tab.id) }, onLongClick = onHold, onDoubleClick = onDoubleTap?.let { { it(tab.id) } }),
    ) {
        Row(
            Modifier.align(Alignment.Center).padding(horizontal = 26.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(14.dp), contentAlignment = Alignment.Center) { tab.mark() }
            Text(
                tab.name,
                color = tab.nameColour,
                fontSize = 12.5.sp,
                fontFamily = FontFamily.Monospace,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (selected) {
            Box(Modifier.align(Alignment.CenterStart).size(26.dp, 32.dp).tappable({ onClose(tab.id) }), contentAlignment = Alignment.Center) {
                Icon(AppIcons.close, closeLabel, tint = Color.White.copy(alpha = 0.6f), modifier = Modifier.size(11.dp))
            }
        }
    }
}
