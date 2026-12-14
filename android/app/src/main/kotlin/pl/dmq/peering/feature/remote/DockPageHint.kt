package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.pager.PagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.theme.PeeringColors

/** Where the dock keeps whether it has been nudged. Null where nothing remembers, which skips the nudge. */
internal val LocalDockNudge = compositionLocalOf<DockNudgeMemory?> { null }

/** The next page's first button shows this far at the edge so the row reads as scrollable. */
internal val DockPeek = 26.dp

private val FadeWidth = 14.dp
private val NudgeDistance = 40.dp
private const val NUDGE_AFTER_MS = 1_600L
private const val NUDGE_OUT_MS = 350
private const val NUDGE_BACK_AFTER_MS = 380L

/** Fades the edge that has more pages behind it. The trailing edge keeps a quarter of its strength, so the page peeking in stays visible. */
internal fun Modifier.dockEdgeFade(state: PagerState): Modifier = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
    .drawWithContent {
        drawContent()
        val hint = DockPagingHint.of(state.pageCount, state.currentPage)
        val edge = FadeWidth.toPx()
        val ink = PeeringColors.onInk
        drawRect(
            Brush.horizontalGradient(listOf(ink.copy(alpha = if (hint.hasPrevious) 0f else 1f), ink), startX = 0f, endX = edge),
            blendMode = BlendMode.DstIn,
        )
        drawRect(
            Brush.horizontalGradient(listOf(ink, ink.copy(alpha = if (hint.hasNext) TRAILING_STRENGTH else 1f)), startX = size.width - edge, endX = size.width),
            blendMode = BlendMode.DstIn,
        )
    }

/** Moves the row once, the first time it is on screen with more than one page, so it reads as scrollable. */
@Composable
internal fun DockNudgeOnce(state: PagerState, memory: DockNudgeMemory?) {
    val pageCount = rememberUpdatedState(state.pageCount)
    val density = LocalDensity.current
    LaunchedEffect(state.pageCount, memory) {
        memory ?: return@LaunchedEffect
        if (!DockPagingHint.shouldNudge(pageCount.value, memory.wasShown(), state.currentPage == 0)) return@LaunchedEffect
        // After the screen has settled, so the move is seen and not spent under the connecting fade.
        delay(NUDGE_AFTER_MS)
        if (state.isScrollInProgress || state.currentPage != 0) return@LaunchedEffect
        memory.markShown()
        val distance = with(density) { NudgeDistance.toPx() }
        state.animateScrollBy(distance, tween(NUDGE_OUT_MS))
        delay(NUDGE_BACK_AFTER_MS)
        state.animateScrollBy(-distance, Motion.spring())
    }
}

private const val TRAILING_STRENGTH = 0.25f
