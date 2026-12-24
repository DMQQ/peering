package pl.dmq.peering.feature.stage

import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeOut
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import pl.dmq.peering.R
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.messageRes

/**
 * Covers the session screen until the first picture of this session is up, and no shorter than the floor. A failure
 * before that is told on the same stage and stays until dismissed; a slow attempt offers a way out. A session whose
 * cover has finished once is not covered again when its screen is reopened.
 */
@Composable
internal fun ConnectingCoverHost(
    active: ActiveSession,
    phase: SessionPhase,
    pictureArrived: Boolean,
    handshaking: Boolean,
    hostName: String?,
    onDismiss: () -> Unit,
    onGiveUp: () -> Unit,
) {
    val returns = active.returns.intValue
    var covering by remember(active, returns) { mutableStateOf(!active.coverFinished) }
    var finishing by remember(active, returns) { mutableStateOf(false) }
    var slow by remember(active, returns) { mutableStateOf(false) }
    val startedAt = remember(active, returns) { SystemClock.elapsedRealtime() }
    val flash = remember(active) { Animatable(0f) }
    val reached = ConnectingCover.reached(sessionReady = phase is SessionPhase.Ready, pictureArrived = pictureArrived)
    val failed = phase is SessionPhase.Failed

    val latestPhase by rememberUpdatedState(phase)
    LaunchedEffect(active, returns) {
        if (returns == 0) return@LaunchedEffect
        delay(ConnectingCover.RETURN_GRACE_MS)
        if (latestPhase !is SessionPhase.Ready) {
            active.coverFinished = false
            covering = true
        }
    }
    LaunchedEffect(active, returns) {
        delay(ConnectingCover.SLOW_AFTER_MS)
        slow = ConnectingCover.isSlow(SystemClock.elapsedRealtime() - startedAt)
    }
    LaunchedEffect(covering, reached, failed, phase == SessionPhase.Ended) {
        if (phase == SessionPhase.Ended) {
            covering = false
            active.coverFinished = true
            return@LaunchedEffect
        }
        if (reached != ConnectingCover.Reached.PICTURE) finishing = false
        val wait = ConnectingCover.finishDelayMs(reached, SystemClock.elapsedRealtime() - startedAt)
        if (failed || wait == null || !covering) return@LaunchedEffect
        delay(wait)
        finishing = true
        // After the ring has closed and the check has begun, so the light lands on the finished mark.
        delay(FLASH_DELAY_MS)
        flash.animateTo(FLASH_PEAK, tween(FLASH_IN_MS))
        flash.animateTo(0f, tween(FLASH_OUT_MS))
        delay((ConnectingCover.FINISH_MS - FLASH_DELAY_MS - FLASH_IN_MS - FLASH_OUT_MS).coerceAtLeast(0L))
        covering = false
        active.coverFinished = true
    }

    val notice = when {
        phase is SessionPhase.Failed -> ConnectingNotice(stringResource(phase.reason.messageRes()), true, stringResource(R.string.connecting_dismiss), onDismiss)
        slow && !finishing && reached != ConnectingCover.Reached.PICTURE ->
            ConnectingNotice(stringResource(R.string.connecting_slow), false)
        else -> null
    }
    val wallpapers = LocalMacWallpapers.current
    val hostId = active.target.hostId
    // Reading and decoding the picture is disk work, which must not run in composition on every frame of the flash.
    val wallpaper by produceState<ImageBitmap?>(null, wallpapers, hostId) {
        value = hostId?.let { withContext(Dispatchers.IO) { wallpapers.cached(it) } }
    }
    AnimatedVisibility(visible = covering, exit = fadeOut(tween(FADE_MS, easing = FastOutSlowInEasing))) {
        BackHandler(enabled = !finishing, onBack = onGiveUp)
        ConnectingSequence(ConnectingCover.step(reached, handshaking, finishing), hostName, wallpaper, notice, flash.value, onGiveUp)
    }
}

private const val FLASH_PEAK = 0.35f
private const val FLASH_DELAY_MS = 300L
private const val FLASH_IN_MS = 100
private const val FLASH_OUT_MS = 350
private const val FADE_MS = 340
