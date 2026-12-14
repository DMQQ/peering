package pl.dmq.peering.feature.stage

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import android.os.SystemClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import kotlinx.coroutines.delay
import kotlin.math.ceil
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.ui.wiring.messageRes
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/**
 * Over a picture that may be frozen on its last frame, from the first stall until the Mac answers again. It is opaque
 * and takes every touch, so nothing is typed or clicked into a picture the Mac no longer shows. It is the connecting
 * stage again, with the steps of the reconnect and Disconnect pinned near the bottom.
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
    val offersRetry = waitSeconds >= RETRY_WORTH_OFFERING_SECONDS && !recovered
    val attempt = (stage as? Stage.Redialling)?.attempt ?: 0
    Box(modifier.fillMaxSize().background(PeeringColors.onInk).consumeTouches()) {
        MacStage(wallpaper, screenDim = 0.3f) { MacLoader(size = 44.dp) }
        if (wallpaper == null) Box(Modifier.align(Alignment.Center)) { MacLoader() }
        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(horizontal = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(TITLE_TOP))
            Crossfade(targetState = title(recovered, hostName), animationSpec = tween(TEXT_FADE_MS), label = "reconnectTitle") { text ->
                Text(text, style = PeeringText.display(28f), color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            // A fixed two-line slot, so nothing below it moves when the wording changes.
            Crossfade(targetState = detailText(stage, failure, waitSeconds, offersRetry), animationSpec = tween(TEXT_FADE_MS), label = "reconnectDetail") { text ->
                Text(
                    text = text,
                    style = PeeringText.footnote,
                    color = PeeringColors.ink.copy(alpha = 0.75f),
                    textAlign = TextAlign.Center,
                    minLines = 2,
                    maxLines = 2,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
            Spacer(Modifier.weight(1f))
            Details(stage, reached, attempt, recovered, offersRetry, onRetry, onDisconnect)
            Spacer(Modifier.height(MacStageLayout.BOTTOM_INSET_DP.dp))
        }
    }
}

/** A fixed block: the steps start at the same place however many there are and the button rests on the bottom edge, so nothing above it shifts when the stage changes. */
@Composable
private fun Details(stage: Stage, reached: ReconnectChecklist.Reached, attempt: Int, recovered: Boolean, offersRetry: Boolean, onRetry: () -> Unit, onDisconnect: () -> Unit) {
    Column(
        Modifier.height((MacStageLayout.TEXT_BOTTOM_DP - MacStageLayout.BOTTOM_INSET_DP).dp).widthIn(max = DETAILS_WIDTH),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ReconnectingSteps(ReconnectChecklist(stage, if (recovered) ReconnectChecklist.Reached.Recovered else reached), attempt)
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Button(
                onClick = onDisconnect,
                enabled = !recovered,
                modifier = Modifier.weight(1f).height(46.dp),
                shape = PillShape,
                colors = ButtonDefaults.buttonColors(
                    containerColor = PeeringColors.destructive,
                    contentColor = PeeringColors.ink,
                    disabledContainerColor = PeeringColors.destructive.copy(alpha = 0f),
                    disabledContentColor = PeeringColors.ink.copy(alpha = 0f),
                ),
            ) {
                Icon(AppIcons.close, contentDescription = null)
                Text(stringResource(R.string.hub_disconnect), style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(start = 8.dp))
            }
            if (offersRetry) {
                Button(
                    onClick = onRetry,
                    modifier = Modifier.weight(1f).height(46.dp),
                    shape = PillShape,
                    colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink),
                ) {
                    Text(stringResource(R.string.reconnect_retry_now), style = PeeringText.subheadlineSemibold)
                }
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
    Stage.MovingToRelay -> R.string.reconnect_detail_relay_move
    Stage.WaitingForHost -> R.string.reconnect_detail_waiting
    is Stage.Redialling -> when (stage.overRelay) {
        true -> R.string.reconnect_detail_relay
        false -> R.string.reconnect_detail_lan
        null -> R.string.reconnect_detail_again
    }
}

/** Between attempts, the countdown when a retry is worth offering and otherwise why the last one failed, then the stage's own wording. */
@Composable
private fun detailText(stage: Stage, failure: SessionFailure?, waitSeconds: Double, offersRetry: Boolean): String = when {
    offersRetry -> stringResource(R.string.reconnect_retry_in, ceil(waitSeconds).toInt())
    failure != null -> stringResource(failure.messageRes())
    else -> stringResource(detail(stage))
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

private const val RETRY_WORTH_OFFERING_SECONDS = 2.0
private const val NANOS_PER_SECOND = 1_000_000_000.0
private const val TICK_MS = 500L
private val TITLE_TOP = 64.dp
private val DETAILS_WIDTH = 340.dp
private const val TEXT_FADE_MS = 300
