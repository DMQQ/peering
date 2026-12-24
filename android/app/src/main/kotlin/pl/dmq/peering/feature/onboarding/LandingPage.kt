package pl.dmq.peering.feature.onboarding

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private val rise = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)

/** The first thing on screen: the app at work, one promise, one way on. */
@Composable
internal fun LandingPage(isCurrent: Boolean, onContinue: () -> Unit, modifier: Modifier = Modifier) {
    val reel = rememberPagerState { landingClips.size }
    val progress = remember { mutableFloatStateOf(0f) }
    val scope = rememberCoroutineScope()
    val moves = rememberMoves()
    Box(modifier.fillMaxSize().background(PeeringColors.backdrop)) {
        LandingReel(reel, isPlaying = isCurrent && rememberInFront(), moves = moves, onProgress = { progress.floatValue = it })
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(
                    0.52f to Color.Transparent,
                    0.71f to PeeringColors.backdrop.copy(alpha = 0.8f),
                    0.82f to PeeringColors.backdrop,
                ),
            ),
        )
        Column(
            Modifier
                .align(Alignment.BottomStart)
                .windowInsetsPadding(WindowInsets.navigationBars)
                .widthIn(max = 460.dp)
                .fillMaxWidth()
                .padding(horizontal = 24.dp)
                .padding(bottom = 18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            ReelDots(reel.currentPage, { progress.floatValue }, moves) { scope.launch { reel.animateScrollToPage(it) } }
            Line(150, moves) {
                Text(
                    stringResource(R.string.landing_title),
                    style = PeeringText.display(size = 44f, tracking = -1.7f, lineHeight = 46f),
                    color = PeeringColors.ink,
                    modifier = Modifier.semantics { heading() },
                )
            }
            Line(300, moves) { Text(stringResource(R.string.landing_body), style = PeeringText.title3, color = PeeringColors.ink.copy(alpha = 0.75f)) }
            Line(450, moves) { OnboardingButton(stringResource(R.string.landing_start), onContinue, Modifier.fillMaxWidth().padding(top = 14.dp)) }
        }
    }
}

/** Each line rises a beat after the one above it. */
@Composable
private fun Line(delayMillis: Long, moves: Boolean, content: @Composable () -> Unit) {
    val shown = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        delay(delayMillis)
        shown.animateTo(1f, tween(700, easing = rise))
    }
    Box(
        Modifier.graphicsLayer {
            alpha = shown.value
            translationY = if (moves) (1f - shown.value) * 26.dp.toPx() else 0f
        },
    ) { content() }
}
