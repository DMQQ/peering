package pl.dmq.peering.feature.onboarding

import androidx.annotation.RawRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import kotlinx.coroutines.delay

/** A bundled clip played once, silently and cropped to fill, over the picture that is its first frame. */
@Composable
internal fun ClipPlayer(
    @RawRes clip: Int,
    isPlaying: Boolean,
    modifier: Modifier = Modifier,
    replay: Int = 0,
    fadesOut: Boolean = false,
    /** How long before the end [onEnd] is called, for a caller that dissolves out of a clip still moving. */
    leadOutMillis: Int = 0,
    onProgress: ((Float) -> Unit)? = null,
    onEnd: () -> Unit,
) {
    val context = LocalContext.current
    val playback = remember(clip) { ClipPlayback(fadesOut) }
    val video = remember(clip) { ClipSurface(context.resources.openRawResourceFd(clip)) }
    var command by remember(clip) { mutableStateOf<ClipCommand?>(null) }
    var issued by remember(clip) { mutableIntStateOf(0) }
    var fadedOut by remember(clip) { mutableStateOf(false) }
    val ended by rememberUpdatedState(onEnd)
    val progressed by rememberUpdatedState(onProgress)
    DisposableEffect(video) { onDispose { video.release() } }
    LaunchedEffect(clip, isPlaying, replay) {
        playback.update(isPlaying, replay)?.let {
            // Rewound here, so the watch below never sees the end of the last run.
            if (it == ClipCommand.Restart) video.rewind()
            command = it
            issued++
        }
    }
    LaunchedEffect(issued) {
        when (val next = command) {
            null -> Unit
            ClipCommand.Play -> video.play()
            ClipCommand.Pause -> video.pause()
            ClipCommand.Restart -> {
                fadedOut = false
                video.play()
            }
            is ClipCommand.StartAfter -> {
                delay(next.millis)
                fadedOut = false
                video.play()
                playback.loaded()
            }
            is ClipCommand.RewindAfter -> {
                delay(next.millis)
                video.pause()
                video.rewind()
                playback.rewound()
            }
        }
    }
    LaunchedEffect(clip, isPlaying, replay) {
        while (isPlaying && !playback.hasEnded) {
            withFrameMillis { it }
            val length = video.durationMillis - leadOutMillis
            if (length <= 0) continue
            val position = video.positionMillis
            progressed?.invoke((position.toFloat() / length).coerceAtMost(1f))
            val over = if (leadOutMillis > 0) position >= length else video.completed
            if (over && playback.end()) {
                ended()
                if (fadesOut) fadedOut = true
            }
        }
    }
    val alpha by animateFloatAsState(
        if (fadedOut) 0f else 1f,
        if (fadedOut) tween(600, delayMillis = 200) else tween(250),
        label = "clip",
    )
    AndroidView(factory = { video.view(it) }, modifier = modifier.graphicsLayer { this.alpha = alpha })
}
