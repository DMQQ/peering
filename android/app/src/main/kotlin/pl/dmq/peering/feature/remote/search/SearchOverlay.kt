package pl.dmq.peering.feature.remote.search

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.RemoteActions
import pl.dmq.peering.feature.remote.RemoteModel
import pl.dmq.peering.feature.remote.RemoteUiState
import pl.dmq.peering.feature.remote.SessionScreenState
import pl.dmq.peering.feature.remote.SourcesPresenter
import pl.dmq.peering.feature.remote.dock.LocalDockApps

/** The search card over the session, and the note about what a pick is still opening. */
@Composable
internal fun SearchOverlay(
    model: RemoteModel,
    state: RemoteUiState,
    screen: SessionScreenState,
    actions: RemoteActions,
    sources: SourcesPresenter,
) {
    val port = LocalSessionSearch.current
    val apps = LocalDockApps.current
    val performer = remember(model, actions, sources, port, apps) {
        SearchPerformer(model, sources, actions, screen, port) { apps?.askWhichWindow(it) == true }
    }
    var opening by remember { mutableStateOf<Opening?>(null) }
    LaunchedEffect(state.hostName == null) { if (state.hostName == null) screen.closeSearch() }
    if (screen.searchShown) BackHandler(onBack = screen::closeSearch)
    val drop = with(LocalDensity.current) { -20.dp.roundToPx() }
    Box(Modifier.fillMaxSize()) {
        AnimatedVisibility(screen.searchShown, enter = fadeIn(), exit = fadeOut()) { SearchScrim(screen::closeSearch) }
        AnimatedVisibility(
            screen.searchShown,
            modifier = Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 12.dp, vertical = 8.dp),
            enter = scaleIn(spring(DAMPING, STIFFNESS), CARD_SCALE, TOP) + slideInVertically(spring(DAMPING, STIFFNESS, IntOffset(1, 1))) { drop } + fadeIn(),
            exit = scaleOut(targetScale = CARD_SCALE, transformOrigin = TOP) + slideOutVertically { drop } + fadeOut(),
        ) {
            SearchCard(
                state,
                onPick = { entry ->
                    screen.closeSearch()
                    opening = performer.perform(entry)?.let { Opening(entry, it) }
                },
                onClose = screen::closeSearch,
            )
        }
        opening?.takeIf { !screen.searchShown }?.let { current ->
            Box(Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(top = 72.dp, start = 12.dp, end = 12.dp)) {
                OpeningNote(current, state.pictureIdentity?.sourceId, performer::isLaunching) { opening = null }
            }
        }
    }
}

/** Light, so the computer stays readable; a touch beside the card closes it and reaches nothing underneath. */
@Composable
private fun SearchScrim(onClose: () -> Unit) {
    val close by rememberUpdatedState(onClose)
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.18f))
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown().consume()
                    close()
                }
            },
    )
}

private const val CARD_SCALE = 0.92f

/** iOS spring of 0.32 s with 0.18 bounce. */
private const val DAMPING = 0.82f
private const val STIFFNESS = 385f
private val TOP = TransformOrigin(0.5f, 0f)
