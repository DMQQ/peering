package pl.dmq.peering.feature.onboarding

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape

private const val DISSOLVE_MS = 900

internal val landingClips = listOf(
    R.drawable.onboarding_landing to R.raw.landing1,
    R.drawable.onboarding_landing2 to R.raw.landing2,
    R.drawable.onboarding_landing3 to R.raw.landing3,
)

/**
 * The landing's clips, one over another: swiped or picked by a dot, and dissolving into the next by itself as each nears
 * its end. The pager under them holds nothing; the pictures are drawn from where it stands rather than slid.
 */
@Composable
internal fun LandingReel(reel: PagerState, isPlaying: Boolean, moves: Boolean, onProgress: (Float) -> Unit) {
    val scope = rememberCoroutineScope()
    Box(Modifier.fillMaxSize()) {
        landingClips.forEachIndexed { index, (poster, clip) ->
            var visits by remember { mutableIntStateOf(0) }
            // Each time a page comes up it starts from the top.
            LaunchedEffect(reel.currentPage == index) { if (reel.currentPage == index) visits++ }
            Box(
                Modifier.fillMaxWidth().aspectRatio(9f / 16f).graphicsLayer {
                    val position = reel.currentPage + reel.currentPageOffsetFraction
                    // Each lies over the one before it and comes in on top, so the screen never dims between two.
                    alpha = (position - (index - 1)).coerceIn(0f, 1f)
                    if (moves) {
                        translationX = (index - position) * size.width * 0.14f
                        val scale = 1f + 0.28f * kotlin.math.abs(index - position).coerceAtMost(1f)
                        scaleX = scale
                        scaleY = scale
                        transformOrigin = TransformOrigin(0.5f, 0f)
                    }
                },
            ) {
                Image(painterResource(poster), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                val shown = reel.currentPage == index
                if (moves && kotlin.math.abs(reel.currentPage - index) <= 1) {
                    ClipPlayer(
                        clip,
                        isPlaying = isPlaying && shown,
                        modifier = Modifier.fillMaxSize(),
                        replay = visits,
                        leadOutMillis = DISSOLVE_MS,
                        onProgress = onProgress.takeIf { shown },
                        onEnd = {
                            scope.launch { reel.animateScrollToPage((index + 1) % landingClips.size, animationSpec = tween(DISSOLVE_MS, easing = FastOutSlowInEasing)) }
                        },
                    )
                }
            }
        }
        HorizontalPager(reel, Modifier.fillMaxSize()) { Box(Modifier.fillMaxSize()) }
    }
}

/** One dot per clip, the current one drawn long and filling as its clip runs. */
@Composable
internal fun ReelDots(page: Int, progress: () -> Float, moves: Boolean, onSelect: (Int) -> Unit) {
    Row {
        landingClips.indices.forEach { index ->
            val shown = page == index
            val label = stringResource(R.string.landing_video, index + 1)
            Box(
                Modifier
                    .height(28.dp)
                    .semantics {
                        contentDescription = label
                        selected = shown
                    }
                    .tappable({ onSelect(index) })
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Box(
                    Modifier
                        .width(if (shown) 30.dp else 7.dp)
                        .height(7.dp)
                        .clip(PillShape)
                        .background(PeeringColors.ink.copy(alpha = 0.35f))
                        .drawBehind {
                            if (!shown) return@drawBehind
                            val run = if (moves) progress() else 1f
                            drawRoundRect(
                                PeeringColors.ink,
                                size = Size(size.height + (size.width - size.height) * run, size.height),
                                cornerRadius = CornerRadius(size.height / 2),
                            )
                        },
                )
            }
        }
    }
}
