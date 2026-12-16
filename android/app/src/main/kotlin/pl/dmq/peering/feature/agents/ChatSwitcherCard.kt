package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What a card of the switcher reports while a finger drags it: where it sits, where the finger is on it, and when it is let go. */
class CardDrag(
    val onBounds: (CellBounds) -> Unit,
    val onStart: () -> Unit,
    val onMove: (Offset) -> Unit,
    val onEnd: () -> Unit,
    val onMoveEarlier: (() -> Unit)?,
    val onMoveLater: (() -> Unit)?,
)

/**
 * One open chat as a tonal card: a small picture of the end of its conversation above its state, name and an options
 * menu. A tap opens the chat, a long press lifts the card to be dragged into a new place. The chat waiting on you is tinted
 * in the caution hue, and the chat you are in is raised a tone.
 */
@Composable
fun ChatSwitcherCard(
    card: SwitcherCard,
    dragging: Boolean,
    drag: CardDrag,
    onOpen: () -> Unit,
    onRename: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val fill = when {
        card.waitsOnYou -> PeeringColors.caution.copy(alpha = 0.16f).compositeOver(PeeringColors.containerHigh)
        card.selected -> PeeringColors.containerHighest
        else -> PeeringColors.containerHigh
    }
    val onStart by rememberUpdatedState(drag.onStart)
    val onMove by rememberUpdatedState(drag.onMove)
    val onEnd by rememberUpdatedState(drag.onEnd)
    val earlier = stringResource(R.string.chat_switcher_move_earlier)
    val later = stringResource(R.string.chat_switcher_move_later)
    val shape = peeringShapes.medium
    Column(
        modifier
            .graphicsLayer {
                val lift = if (dragging) 1.04f else 1f
                scaleX = lift
                scaleY = lift
            }
            .shadow(if (dragging) 8.dp else 0.dp, shape)
            .clip(shape)
            .background(fill)
            .then(if (card.selected && !card.waitsOnYou) Modifier.border(1.5.dp, PeeringColors.ink.copy(alpha = 0.4f), shape) else Modifier)
            .onGloballyPositioned { drag.onBounds(it.boundsInRoot().let { r -> CellBounds(r.left, r.top, r.right, r.bottom) }) }
            .clickable(onClick = onOpen)
            .pointerInput(card.id) {
                detectDragGesturesAfterLongPress(
                    onDragStart = { onStart() },
                    onDrag = { change, _ ->
                        change.consume()
                        onMove(change.position)
                    },
                    onDragEnd = { onEnd() },
                    onDragCancel = { onEnd() },
                )
            }
            .semantics(mergeDescendants = true) {
                selected = card.selected
                customActions = listOfNotNull(
                    drag.onMoveEarlier?.let { move -> CustomAccessibilityAction(earlier) { move(); true } },
                    drag.onMoveLater?.let { move -> CustomAccessibilityAction(later) { move(); true } },
                )
            },
    ) {
        ChatMiniature(card.lines, fill, Modifier.fillMaxWidth().height(CARD_PICTURE_HEIGHT).padding(6.dp))
        CardFooter(card, onRename, onClose)
    }
}

@Composable
private fun CardFooter(card: SwitcherCard, onRename: () -> Unit, onClose: () -> Unit) {
    var menuOpen by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        ChatStateMark(card.state, size = 14.dp)
        Text(
            card.title,
            style = PeeringText.footnote.copy(fontWeight = FontWeight.SemiBold),
            color = PeeringColors.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Box {
            IconButton(onClick = { menuOpen = true }, Modifier.size(40.dp)) {
                Icon(AppIcons.more, contentDescription = stringResource(R.string.chat_switcher_card_options, card.title), tint = PeeringColors.muted, modifier = Modifier.size(18.dp))
            }
            PeeringMenu(menuOpen, { menuOpen = false }) {
                PeeringMenuItem(stringResource(R.string.agents_rename), icon = AppIcons.edit, onClick = {
                    menuOpen = false
                    onRename()
                })
                PeeringMenuItem(stringResource(R.string.agents_close_chat_menu), icon = AppIcons.close, destructive = true, onClick = {
                    menuOpen = false
                    onClose()
                })
            }
        }
    }
}

private val CARD_PICTURE_HEIGHT = 176.dp
