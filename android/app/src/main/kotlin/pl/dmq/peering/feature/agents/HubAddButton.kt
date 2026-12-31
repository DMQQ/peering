package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.TerminalGlyphs
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** The + in the corner, and how much a list must leave clear at its end to scroll its last item above it. */
internal object HubAddMetrics {
    val size = 56.dp
    val margin = 16.dp
    val clearance = size + margin * 2
}

private val Slop = 12.dp

/** Starts a chat. Held, it opens the agents and the same finger slides on to one and lifts there. */
@Composable
internal fun HubAddButton(picksOnHold: Boolean, board: SlidePick, onOpen: () -> Unit, onPick: (String) -> Unit, modifier: Modifier = Modifier) {
    val haptics = LocalHapticFeedback.current
    val open by rememberUpdatedState(onOpen)
    val pick by rememberUpdatedState(onPick)
    var place by remember { mutableStateOf<LayoutCoordinates?>(null) }
    fun inWindow(point: Offset) = place?.takeIf { it.isAttached }?.localToWindow(point) ?: point
    Box(
        modifier
            .navigationBarsPadding()
            .padding(HubAddMetrics.margin)
            .size(HubAddMetrics.size)
            .clip(peeringShapes.medium)
            .background(PeeringColors.accent)
            .tappable(onOpen)
            .onGloballyPositioned { place = it }
            .pointerInput(picksOnHold, board) {
                if (!picksOnHold) return@pointerInput
                detectDragGesturesAfterLongPress(
                    onDragStart = {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        board.begin(inWindow(it), Slop.toPx())
                        open()
                    },
                    onDragEnd = { board.lift()?.let(pick) },
                    onDragCancel = board::cancel,
                ) { change, _ -> board.slide(inWindow(change.position)) }
            },
        contentAlignment = Alignment.Center,
    ) {
        Icon(TerminalGlyphs.add, contentDescription = stringResource(R.string.agents_new_chat), tint = Color.White, modifier = Modifier.size(24.dp))
    }
}
