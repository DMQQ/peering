package pl.dmq.peering.feature.stage

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PausedCardShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/**
 * Over a ready session that has had no picture for a while: a touch would land on whatever the Mac shows at that spot,
 * so the card takes every touch. [session] is what identifies the connection, so that the wait starts over on a new one.
 */
@Composable
internal fun StreamPausedCard(
    session: Any,
    sessionReady: Boolean,
    hasPicture: Boolean,
    stalled: Boolean,
    reconnecting: Boolean,
    onRetry: () -> Unit,
    onDisconnect: () -> Unit,
) {
    val wait = PausedCardTimer.delayMs(sessionReady, hasPicture, reconnecting)
    var shown by remember(session) { mutableStateOf(false) }
    LaunchedEffect(session, wait) {
        shown = false
        if (wait != null) {
            delay(wait)
            shown = true
        }
    }
    if (!shown || wait == null) return
    Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = 0.18f)).consumeTouches(), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .padding(horizontal = 12.dp)
                .widthIn(max = 440.dp)
                .fillMaxWidth()
                .height(172.dp)
                .background(PeeringColors.onInk.copy(alpha = 0.7f), PausedCardShape)
                .background(PeeringColors.surface, PausedCardShape)
                .padding(18.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(AppIcons.pause, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.85f), modifier = Modifier.size(20.dp))
                Text(stringResource(R.string.stream_paused_title), style = PeeringText.headline, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(
                stringResource(if (stalled) R.string.stream_paused_none else R.string.stream_paused_opening),
                style = PeeringText.subheadline,
                color = PeeringColors.ink.copy(alpha = 0.65f),
                minLines = 2,
                maxLines = 2,
                modifier = Modifier.padding(top = 8.dp),
            )
            Spacer(Modifier.weight(1f))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ConnectingDisconnectButton(onDisconnect, Modifier.weight(1f))
                Button(
                    onClick = onRetry,
                    modifier = Modifier.weight(1f).height(46.dp),
                    shape = PillShape,
                    colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink),
                ) { Text(stringResource(R.string.reconnect_retry_now), style = PeeringText.subheadlineSemibold) }
            }
        }
    }
}
