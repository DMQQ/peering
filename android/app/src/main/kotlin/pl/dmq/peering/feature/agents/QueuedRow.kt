package pl.dmq.peering.feature.agents

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A message held by the computer behind the running turn. A long press takes it out of the queue. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun QueuedRow(text: String, position: Int, total: Int, onRemove: () -> Unit, modifier: Modifier = Modifier) {
    var menuOpen by remember { mutableStateOf(false) }
    val hint = stringResource(R.string.agents_queued_hint)
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
        Box(Modifier.padding(start = 40.dp)) {
            Column(
                Modifier
                    .combinedClickable(onClick = { menuOpen = true }, onLongClick = { menuOpen = true })
                    .semantics(mergeDescendants = true) { stateDescription = hint },
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(5.dp),
            ) {
                Text(
                    text,
                    style = PeeringText.body.copy(fontSize = 16.sp),
                    color = PeeringColors.ink,
                    modifier = Modifier
                        .alpha(0.6f)
                        .drawBehind {
                            val dash = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))
                            drawRoundRect(
                                color = PeeringColors.ink.copy(alpha = 0.2f),
                                cornerRadius = CornerRadius(14.dp.toPx()),
                                style = Stroke(width = 1.dp.toPx(), pathEffect = dash),
                            )
                        }
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                )
                QueuedCaption(position, total)
            }
            PeeringMenu(menuOpen, { menuOpen = false }) {
                PeeringMenuItem(stringResource(R.string.agents_queued_remove), icon = AppIcons.close, destructive = true, onClick = {
                    menuOpen = false
                    onRemove()
                })
            }
        }
    }
}

@Composable
private fun QueuedCaption(position: Int, total: Int) {
    val pulse by rememberInfiniteTransition(label = "queued").animateFloat(
        initialValue = 1f,
        targetValue = 0.35f,
        animationSpec = infiniteRepeatable(tween(900), RepeatMode.Reverse),
        label = "clock",
    )
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(AgentIcons.clock, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.4f), modifier = Modifier.size(10.dp).alpha(pulse))
        Text(
            if (total > 1) stringResource(R.string.agents_queued_of, position, total) else stringResource(R.string.agents_queued_after_turn),
            style = PeeringText.caption2.copy(fontSize = 10.5.sp),
            color = PeeringColors.ink.copy(alpha = 0.4f),
        )
    }
}
