package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.AgentSessionState

internal data class ChatTileActions(
    val onOpen: (SessionCard) -> Unit,
    val onNewChatHere: (SessionCard) -> Unit,
    val onRename: (SessionCard) -> Unit,
    val onEnd: (SessionCard) -> Unit,
)

/**
 * The open chats as cards, two to a row. A long press lifts a card: dragged, it takes another's place; let go where it
 * was, it opens the card's menu.
 */
@Composable
internal fun HubChatGrid(cards: List<SessionCard>, actions: ChatTileActions, onReordered: (List<String>) -> Unit) {
    var working by remember(cards.map { it.id }) { mutableStateOf(cards.map { it.id }) }
    var dragging by remember { mutableStateOf<String?>(null) }
    var menuFor by remember { mutableStateOf<String?>(null) }
    val cells = remember { mutableMapOf<String, CellBounds>() }
    val reorder = remember { SwitcherReorder() }
    val haptics = LocalHapticFeedback.current
    val byID = cards.associateBy { it.id }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        working.mapNotNull(byID::get).chunked(2).forEach { pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                pair.forEach { card ->
                    val drag = TileDrag(
                        onStart = {
                            dragging = card.id
                            reorder.reset()
                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        },
                        onMove = { x, y -> reorder.hover(working, card.id, x, y, cells)?.let { working = it } },
                        onEnd = { moved ->
                            dragging = null
                            reorder.reset()
                            if (moved) onReordered(working) else menuFor = card.id
                        },
                    )
                    Box(Modifier.weight(1f).zIndex(if (dragging == card.id) 1f else 0f)) {
                        ChatTile(card, dragging == card.id, drag, onBounds = { cells[card.id] = it }, onOpen = { actions.onOpen(card) })
                        ChatTileMenu(card, menuFor == card.id, { menuFor = null }, actions)
                    }
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

private class TileDrag(val onStart: () -> Unit, val onMove: (x: Float, y: Float) -> Unit, val onEnd: (moved: Boolean) -> Unit)

@Composable
private fun ChatTile(card: SessionCard, lifted: Boolean, drag: TileDrag, onBounds: (CellBounds) -> Unit, onOpen: () -> Unit) {
    val current by rememberUpdatedState(drag)
    var position by remember { mutableStateOf<LayoutCoordinates?>(null) }
    val slop = LocalViewConfiguration.current.touchSlop
    HubTile(
        title = card.title,
        waitsOnYou = card.state == SessionCardState.NEEDS_YOU,
        mark = { ChatStateMark(card.state.sessionState(), size = 18.dp) },
        modifier = Modifier
            .graphicsLayer {
                val scale = if (lifted) 1.04f else 1f
                scaleX = scale
                scaleY = scale
            }
            .onGloballyPositioned {
                position = it
                it.boundsInRoot().let { r -> onBounds(CellBounds(r.left, r.top, r.right, r.bottom)) }
            }
            .clickable(onClick = onOpen)
            .pointerInput(card.id) {
                var travelled = Offset.Zero
                detectDragGesturesAfterLongPress(
                    onDragStart = {
                        travelled = Offset.Zero
                        current.onStart()
                    },
                    onDrag = { change, amount ->
                        change.consume()
                        travelled += amount
                        val origin = position?.boundsInRoot()?.topLeft
                        if (origin != null) current.onMove(origin.x + change.position.x, origin.y + change.position.y)
                    },
                    onDragEnd = { current.onEnd(travelled.getDistance() > slop) },
                    onDragCancel = { current.onEnd(travelled.getDistance() > slop) },
                )
            },
    ) {
        if (card.recent.isEmpty()) {
            DigestFace(card)
        } else {
            ChatMiniature(card.recent, PeeringColors.backdrop, Modifier.fillMaxSize().padding(top = 28.dp, start = 8.dp, end = 8.dp, bottom = 8.dp))
        }
        WindowBar()
    }
}

private fun SessionCardState.sessionState(): AgentSessionState = when (this) {
    SessionCardState.WORKING -> AgentSessionState.WORKING
    SessionCardState.NEEDS_YOU -> AgentSessionState.AWAITING_APPROVAL
    SessionCardState.FAILED -> AgentSessionState.FAILED
    SessionCardState.ENDED, SessionCardState.PAUSED -> AgentSessionState.EXITED
    SessionCardState.IDLE -> AgentSessionState.IDLE
}

@Composable
private fun WindowBar() {
    Row(
        Modifier.fillMaxWidth().height(28.dp).background(PeeringColors.ink.copy(alpha = 0.04f)).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        repeat(3) { Box(Modifier.size(7.dp).clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.2f))) }
    }
}

@Composable
private fun DigestFace(card: SessionCard) {
    Column(Modifier.fillMaxSize().padding(start = 16.dp, end = 16.dp, top = 40.dp, bottom = 18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            card.directory.trimEnd('/').substringAfterLast('/'),
            style = PeeringText.caption.copy(fontSize = 11.sp, fontFamily = FontFamily.Monospace),
            color = PeeringColors.ink.copy(alpha = 0.5f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        card.preview?.let {
            Text(it, style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.8f), maxLines = 8, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun ChatTileMenu(card: SessionCard, open: Boolean, close: () -> Unit, actions: ChatTileActions) {
    PeeringMenu(open, close) {
        PeeringMenuItem(stringResource(R.string.agents_new_chat_here), icon = AgentIcons.plus, onClick = {
            close()
            actions.onNewChatHere(card)
        })
        PeeringMenuItem(stringResource(R.string.agents_rename), icon = AppIcons.edit, onClick = {
            close()
            actions.onRename(card)
        })
        PeeringMenuItem(stringResource(R.string.hub_end), icon = AppIcons.close, destructive = true, onClick = {
            close()
            actions.onEnd(card)
        })
    }
}
