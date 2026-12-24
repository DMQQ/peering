package pl.dmq.peering.feature.stage

import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.wiring.messageRes

/**
 * Over a picture that may be frozen on its last frame, from the first stall until the Mac answers again. It is opaque
 * and takes every touch, so nothing is typed or clicked into a picture the Mac no longer shows. It is the connecting
 * stage again, with the steps of the reconnect.
 */
@Composable
internal fun ReconnectingCard(
    stage: Stage,
    recovered: Boolean,
    reached: ReconnectChecklist.Reached,
    hostName: String?,
    wallpaper: ImageBitmap?,
    failure: SessionFailure?,
    nextAttemptAtSeconds: Double?,
    onRetry: () -> Unit,
    onDisconnect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val waitSeconds = secondsUntil(nextAttemptAtSeconds)
    val shown = if (recovered) ReconnectChecklist.Reached.Recovered else reached
    val kind = ReconnectDetail.kind(waitSeconds, hasFailure = failure != null)
    val offersRetry = kind == ReconnectDetail.Kind.COUNTDOWN && !recovered
    Box(modifier.fillMaxSize().background(PeeringColors.onInk).consumeTouches()) {
        MacStage(wallpaper, screenDim = 0.3f) { ConnectProgressMark(ReconnectDetail.markStage(shown), isComplete = recovered) }
        LinkStageText(
            title = title(recovered, hostName),
            detail = when (kind) {
                ReconnectDetail.Kind.COUNTDOWN -> stringResource(R.string.reconnect_retry_in, ceil(waitSeconds).toInt())
                ReconnectDetail.Kind.FAILURE -> stringResource(failure?.messageRes() ?: detail(stage))
                ReconnectDetail.Kind.STAGE -> stringResource(detail(stage))
            },
            buttons = { Buttons(recovered, offersRetry, onRetry, onDisconnect) },
            steps = { ReconnectingSteps(ReconnectChecklist(stage, shown), (stage as? Stage.Redialling)?.attempt ?: 0) },
        )
    }
}

@Composable
private fun Buttons(recovered: Boolean, offersRetry: Boolean, onRetry: () -> Unit, onDisconnect: () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ConnectingDisconnectButton(onDisconnect, Modifier.weight(1f), enabled = !recovered)
        if (offersRetry) {
            Button(
                onClick = onRetry,
                modifier = Modifier.weight(1f).height(46.dp),
                shape = PillShape,
                colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink),
            ) {
                Icon(AppIcons.refresh, contentDescription = null)
                Text(stringResource(R.string.reconnect_retry_now), style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(start = 8.dp))
            }
        }
    }
}

@Composable
private fun title(recovered: Boolean, hostName: String?): String = when {
    recovered -> stringResource(R.string.reconnect_recovered)
    hostName == null -> stringResource(R.string.reconnect_title)
    else -> stringResource(R.string.remote_reconnecting, hostName)
}

private fun detail(stage: Stage): Int = when (stage) {
    Stage.WaitingForHost -> R.string.reconnect_detail_waiting
    is Stage.Redialling -> when (stage.overRelay) {
        true -> R.string.reconnect_detail_relay
        false -> R.string.reconnect_detail_lan
        null -> R.string.reconnect_detail_again
    }
}

/** Seconds until the next attempt, redrawn twice a second; 0 when none is scheduled. */
@Composable
private fun secondsUntil(dueAtSeconds: Double?): Double {
    if (dueAtSeconds == null) return 0.0
    val now by produceState(SystemClock.elapsedRealtimeNanos() / NANOS_PER_SECOND, dueAtSeconds) {
        while (true) {
            value = SystemClock.elapsedRealtimeNanos() / NANOS_PER_SECOND
            delay(TICK_MS)
        }
    }
    return (dueAtSeconds - now).coerceAtLeast(0.0)
}

private const val NANOS_PER_SECOND = 1_000_000_000.0
private const val TICK_MS = 500L
