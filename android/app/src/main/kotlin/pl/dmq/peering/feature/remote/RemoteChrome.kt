package pl.dmq.peering.feature.remote

import android.content.res.Configuration
import androidx.compose.animation.AnimatedVisibility
import pl.dmq.peering.ui.kit.Motion
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.draw.alpha
import pl.dmq.peering.feature.remote.dock.DockCardState
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.caret.reportsTypingStatus
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.SessionIcons

/**
 * Everything drawn over the picture: what the picture says while it has none, the chrome in the arrangement the phone's
 * orientation calls for, and in immersive mode the one button that brings the chrome back.
 */
@Composable
fun RemoteChrome(
    state: ChromeState,
    handlers: ChromeHandlers,
    panel: @Composable (SessionPanel) -> Unit,
    modifier: Modifier = Modifier,
) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    val insets = WindowInsets.systemBars.union(WindowInsets.displayCutout)
    val card = remember { DockCardState() }
    Box(modifier.fillMaxSize().windowInsetsPadding(insets)) {
        PictureStatus(state.overlay.picture, state.overlay.hostName, handlers.onRetry, Modifier.align(Alignment.Center))
        AnimatedVisibility(visible = state.shown, enter = Motion.enter, exit = Motion.leave) {
            if (landscape) LandscapeChrome(state, handlers, panel) else PortraitChrome(state, handlers, card, panel)
        }
    }
    if (state.shown && state.statusExpanded) StatusScrim(handlers.onPillTap)
    Box(modifier.fillMaxSize().windowInsetsPadding(insets)) {
        AnimatedVisibility(visible = state.shown, modifier = Modifier.align(Alignment.TopCenter), enter = Motion.enter, exit = Motion.leave) {
            val width = if (landscape) Modifier.widthIn(max = LANDSCAPE_BAR_WIDTH) else Modifier
            StatusTopBar(
                state.status,
                handlers.status,
                state.statusExpanded,
                // While an app's card is up the pill is part of what is dimmed behind it.
                if (card.shownApp != null) card::close else handlers.onPillTap,
                width.padding(top = ChromeMetrics.edgeInset).alpha(if (card.shownApp != null) 0.4f else 1f).reportsTypingStatus(),
            )
        }
        AnimatedVisibility(
            visible = state.immersive && !state.shown,
            modifier = Modifier.align(Alignment.TopEnd).padding(ChromeMetrics.edgeInset),
            enter = Motion.enter,
            exit = Motion.leave,
        ) {
            CircleGlassButton(SessionIcons.exitImmersive, stringResource(R.string.remote_show_controls), handlers.onReveal)
        }
    }
}

/** Dims what is behind the open card and takes the touch: a tap or a drag beside it closes it and reaches nothing underneath. */
@Composable
private fun StatusScrim(onClose: () -> Unit) {
    val close by rememberUpdatedState(onClose)
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f))
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown().consume()
                    close()
                }
            },
    )
}

private val LANDSCAPE_BAR_WIDTH = 460.dp
