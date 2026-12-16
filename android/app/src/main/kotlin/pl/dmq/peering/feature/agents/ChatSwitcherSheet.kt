package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import androidx.compose.animation.core.VisibilityThreshold
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.AgentTabOrder
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.PeeringSheet

/**
 * The open chats as a grid of cards in a bottom sheet. Tapping a card opens that chat, a long press lifts one so it can
 * be dragged over the others into a new place, and the order is kept when it is let go. The sheet closes with back, a
 * swipe down or a tap outside it, as any Material sheet does.
 */
@Composable
fun ChatSwitcherSheet(
    cards: List<SwitcherCard>,
    onOpen: (String) -> Unit,
    onRename: (String) -> Unit,
    onClose: (String) -> Unit,
    onReordered: (List<String>) -> Unit,
    onDismiss: () -> Unit,
) {
    var working by remember { mutableStateOf(cards.map { it.id }) }
    val ids = AgentTabOrder.applied(working, cards.map { it.id })
    val byID = cards.associateBy { it.id }
    var dragging by remember { mutableStateOf<String?>(null) }
    val cells = remember { mutableMapOf<String, CellBounds>() }
    val reorder = remember { SwitcherReorder() }
    val haptics = LocalHapticFeedback.current
    PeeringSheet(onDismiss = onDismiss, title = stringResource(R.string.agents_chats_title)) {
        LazyVerticalGrid(
            columns = GridCells.Fixed(2),
            modifier = Modifier.fillMaxWidth().weight(1f, fill = false),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(ids, key = { it }) { id ->
                val card = byID[id] ?: return@items
                val index = ids.indexOf(id)
                val drag = CardDrag(
                    onBounds = { cells[id] = it },
                    onStart = {
                        dragging = id
                        reorder.reset()
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    },
                    onMove = { local ->
                        val origin = cells[id] ?: return@CardDrag
                        reorder.hover(ids, id, origin.left + local.x, origin.top + local.y, cells)?.let { working = it }
                    },
                    onEnd = {
                        dragging = null
                        reorder.reset()
                        onReordered(ids)
                    },
                    onMoveEarlier = ids.getOrNull(index - 1)?.let { neighbour -> { nudge(ids, id, neighbour) { working = it; onReordered(it) } } },
                    onMoveLater = ids.getOrNull(index + 1)?.let { neighbour -> { nudge(ids, id, neighbour) { working = it; onReordered(it) } } },
                )
                ChatSwitcherCard(
                    card = card,
                    dragging = dragging == id,
                    drag = drag,
                    onOpen = { onOpen(id) },
                    onRename = { onRename(id) },
                    onClose = { onClose(id) },
                    modifier = Modifier
                        .animateItem(placementSpec = Motion.spring(IntOffset.VisibilityThreshold))
                        .zIndex(if (dragging == id) 1f else 0f),
                )
            }
        }
    }
}

/** The keyboard and TalkBack way to reorder: [moved] takes the place of the card next to it. */
private fun nudge(ids: List<String>, moved: String, neighbour: String, apply: (List<String>) -> Unit) {
    apply(AgentTabOrder.moving(moved, neighbour, ids))
}
