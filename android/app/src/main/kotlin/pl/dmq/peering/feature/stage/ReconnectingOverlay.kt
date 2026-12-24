package pl.dmq.peering.feature.stage

import android.os.SystemClock
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.delay
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.ui.kit.Motion

/**
 * Shows the reconnect card through [ReconnectCardGate]: a blip too short to matter never shows it, and once it has
 * shown it finishes its steps and fades out as one piece. The card fades in over 0.6 s and out over 0.225 s and does
 * not scale on exit.
 */
@Composable
internal fun ReconnectingOverlay(
    stage: Stage?,
    linkRecovered: Boolean,
    reached: ReconnectChecklist.Reached,
    hostName: String?,
    wallpaper: ImageBitmap?,
    failure: SessionFailure?,
    nextAttemptAtSeconds: Double?,
    onRetry: () -> Unit,
    onDisconnect: () -> Unit,
) {
    val gate = remember { ReconnectCardGate() }
    var version by remember { mutableIntStateOf(0) }
    LaunchedEffect(stage, linkRecovered) {
        gate.update(stage, linkRecovered, SystemClock.elapsedRealtime())
        version++
        while (true) {
            val wake = gate.nextWakeMs() ?: break
            delay((wake - SystemClock.elapsedRealtime()).coerceAtLeast(0L))
            gate.advance(SystemClock.elapsedRealtime())
            version++
        }
    }
    val alpha by animateFloatAsState(
        targetValue = if (gate.visible) 1f else 0f,
        animationSpec = if (gate.visible) tween(ReconnectCardGate.FADE_IN_MS, easing = Motion.glide) else tween(ReconnectCardGate.FADE_OUT_MS.toInt()),
        label = "reconnectAlpha",
    )
    val shown = gate.stage
    if (version >= 0 && gate.present && shown != null) {
        ReconnectingCard(shown, gate.recovered, reached, hostName, wallpaper, failure, nextAttemptAtSeconds, onRetry, onDisconnect, Modifier.graphicsLayer { this.alpha = alpha })
    }
}
