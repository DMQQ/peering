package pl.dmq.peering.feature.agents

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitTouchSlopOrCancellation
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.kit.relativeTime
import pl.dmq.peering.ui.kit.rememberMotionDistances
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The agents a new chat can be started with, as one card over the + it opens from. A tap on the dimmed page closes it. */
@Composable
internal fun AgentPicker(
    visible: Boolean,
    agents: List<AgentOption>,
    usage: List<AgentUsage>,
    board: SlidePick,
    onChoose: (String) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val haptics = LocalHapticFeedback.current
    val scroll = rememberScrollState()
    LaunchedEffect(board.hovered) { if (board.hovered != null) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove) }
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.BottomEnd) {
        AnimatedVisibility(visible, enter = Motion.enter, exit = Motion.leave) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.55f))
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onDismiss),
            )
        }
        AnimatedVisibility(visible, enter = Motion.enterRising(rememberMotionDistances().risePx), exit = Motion.leave) {
            Column(
                Modifier
                    .statusBarsPadding()
                    .navigationBarsPadding()
                    .padding(HubAddMetrics.margin)
                    .widthIn(max = 320.dp)
                    .cardBackground()
                    .verticalScroll(scroll)
                    .slidesToPick(board, scroll, onChoose)
                    .padding(10.dp),
            ) {
                agents.forEach { agent ->
                    AgentRow(agent, usage.firstOrNull { it.agentID == agent.id }, isUnderFinger = board.hovered == agent.id, Modifier.slideTarget(agent.id, board)) { onChoose(agent.id) }
                }
            }
        }
    }
}

/** For a finger that came down among the rows. Inside the scroller, which takes every drag it sees first. Not while they scroll: the drag moves them, and lifting would pick whichever arrived. */
private fun Modifier.slidesToPick(board: SlidePick, scroll: ScrollState, onPick: (String) -> Unit): Modifier = composed {
    val pick by rememberUpdatedState(onPick)
    var place by remember { mutableStateOf<LayoutCoordinates?>(null) }
    onGloballyPositioned { place = it }.pointerInput(board, scroll) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            val origin = place
            if (scroll.maxValue > 0 || origin == null) return@awaitEachGesture
            val moved = awaitTouchSlopOrCancellation(down.id) { change, _ -> change.consume() } ?: return@awaitEachGesture
            board.begin(origin.localToWindow(down.position), slop = 0f)
            board.slide(origin.localToWindow(moved.position))
            val lifted = drag(moved.id) {
                board.slide(origin.localToWindow(it.position))
                it.consume()
            }
            if (lifted) board.lift()?.let(pick) else board.cancel()
        }
    }
}

private fun Modifier.slideTarget(id: String, board: SlidePick): Modifier = composed {
    DisposableEffect(id, board) { onDispose { board.withdraw(id) } }
    onGloballyPositioned { board.offer(id, it.boundsInWindow()) }
}

/** One agent: who it is and what it is doing right now. */
@Composable
private fun AgentRow(agent: AgentOption, usage: AgentUsage?, isUnderFinger: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 62.dp)
            .clip(PillShape)
            .background(PeeringColors.ink.copy(alpha = if (isUnderFinger) 0.12f else 0f))
            .tappable(onClick)
            .padding(horizontal = 14.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Icon(AgentBrand.of(agent.id).icon(), contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(30.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                agent.name,
                style = PeeringText.subheadlineSemibold.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
                color = PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            UsageLine(usage)
        }
    }
}

@Composable
private fun UsageLine(usage: AgentUsage?) {
    val style = PeeringText.caption
    when {
        usage != null && usage.needsYou > 0 -> Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(AgentIcons.hand, contentDescription = null, tint = PeeringColors.caution, modifier = Modifier.size(11.dp))
            Text(stringResource(R.string.agents_waiting_on_you, usage.needsYou), style = style, color = PeeringColors.caution)
        }
        usage != null && usage.working > 0 ->
            Text(stringResource(R.string.agents_working_count, usage.working), style = style, color = PeeringColors.ink.copy(alpha = 0.85f))
        usage != null && usage.open > 0 ->
            Text(
                pluralStringResource(R.plurals.agents_open_count, usage.open, usage.open) + "  ·  " + lastUsed(usage),
                style = style,
                color = PeeringColors.muted,
            )
        else -> Text(lastUsed(usage), style = style, color = PeeringColors.muted)
    }
}

@Composable
private fun lastUsed(usage: AgentUsage?): String {
    val unix = usage?.lastUsedUnix ?: return stringResource(R.string.agents_never_used)
    val ago = LocalContext.current.resources.relativeTime(unix * 1_000L)
    return stringResource(R.string.agents_last_used, ago)
}
