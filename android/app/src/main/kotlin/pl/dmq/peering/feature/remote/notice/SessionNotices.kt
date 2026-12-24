package pl.dmq.peering.feature.remote.notice

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import android.content.res.Configuration
import kotlinx.coroutines.delay
import pl.dmq.peering.feature.remote.PicturePlaceholder
import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SessionScreenState
import pl.dmq.peering.feature.remote.caret.LocalTypingArea
import pl.dmq.peering.session.screen.notice.PausedStream

/** The computer's own notice over the picture, supplied by whoever holds the session. It takes the height covered below. */
val LocalHostNotices = compositionLocalOf<(@Composable (keyboardShown: Boolean, covered: Dp) -> Unit)?> { null }

/** What lies over the picture and under the chrome: the computer's notice, then a paused stream's card or the wait for the first picture. */
@Composable
internal fun SessionNotices(state: RemoteUiState, screen: SessionScreenState, onRetry: () -> Unit, onDisconnect: () -> Unit) {
    val covered = coveredHeight(screen)
    LocalHostNotices.current?.invoke(screen.keyboardShown, covered)
    val due = PausedStream.isDue(state.hostName != null, state.reconnecting, state.pictureState == PictureState.LIVE)
    var paused by remember { mutableStateOf(false) }
    // Keyed on the computer too: a card raised for one stream stayed up over the next.
    LaunchedEffect(due, state.hostName) {
        paused = false
        if (!due) return@LaunchedEffect
        delay(PausedStream.DELAY_MILLIS)
        paused = true
    }
    if (paused && due) {
        StreamPausedCard(state.pictureState, onRetry, onDisconnect, covered)
    } else if (state.pictureState == PictureState.WAITING || state.pictureState == PictureState.STALLED) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { PicturePlaceholder(state.hostName) }
    }
}

/** How much of the foot of the screen an open sheet or the keyboard bar takes, so a notice's buttons stay clear of it. */
@Composable
private fun coveredHeight(screen: SessionScreenState): Dp {
    val area = LocalTypingArea.current
    val portrait = LocalConfiguration.current.orientation != Configuration.ORIENTATION_LANDSCAPE
    val cover = area.panel.takeIf { screen.openPanel != null && portrait } ?: area.keyboardBar.takeIf { screen.keyboardShown }
    val canvas = area.canvas
    if (cover == null || canvas == null) return 0.dp
    return with(LocalDensity.current) { (canvas.bottom - cover.top).coerceAtLeast(0f).toDp() }
}
