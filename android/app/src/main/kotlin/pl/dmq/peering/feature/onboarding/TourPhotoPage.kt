package pl.dmq.peering.feature.onboarding

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PhotoCardShape
import kotlin.math.abs
import kotlin.math.min

/**
 * A photograph over most of the screen, and under it the words on plain dark. [offset] is how many pages this one stands
 * to the right of the screen, so picture, frame and words travel at three speeds.
 */
@Composable
internal fun TourPhotoPage(page: OnboardingPage, isCurrent: Boolean, offset: () -> Float, modifier: Modifier = Modifier) {
    val moves = rememberMoves()
    Column(modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Photo(page, isCurrent, offset, moves, Modifier.weight(1f).fillMaxWidth())
        // Scrolls only where a language or a large text size does not fit the fixed block.
        Column(
            Modifier
                .height(if (page.offersMacDownload) 360.dp else 196.dp)
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .graphicsLayer {
                    val away = if (moves) offset() else 0f
                    translationX = away * size.width * 0.45f
                    alpha = 1f - min(abs(away) * 1.6f, 1f)
                }
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 22.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            StreamingText(
                stringResource(page.title),
                isCurrent,
                PeeringText.display(size = 32f, tracking = -1.1f, lineHeight = 36f),
                PeeringColors.ink,
                Modifier.semantics { heading() },
            )
            Body(page, isCurrent)
        }
    }
}

@Composable
private fun Body(page: OnboardingPage, isCurrent: Boolean) {
    val body = stringResource(page.body)
    if (!page.offersMacDownload) {
        StreamingText(body, isCurrent, PeeringText.body, PeeringColors.ink.copy(alpha = 0.72f), delayMillis = 450)
        return
    }
    val alpha by animateFloatAsState(if (isCurrent) 1f else 0f, tween(400, delayMillis = 400), label = "steps")
    Box(Modifier.graphicsLayer { this.alpha = alpha }) { OnboardingMacSteps(whyDownload = body) }
}

@Composable
private fun Photo(page: OnboardingPage, isCurrent: Boolean, offset: () -> Float, moves: Boolean, modifier: Modifier) {
    Box(
        modifier.graphicsLayer {
            val turn = if (moves) offset().coerceIn(-1f, 1f) else 0f
            val scale = 1f - abs(turn) * 0.18f
            scaleX = scale
            scaleY = scale
            rotationY = turn * -30f
            alpha = 1f - abs(turn) * 0.5f
        },
    ) {
        Box(Modifier.fillMaxSize().clip(PhotoCardShape)) {
            val lag = Modifier.fillMaxSize().graphicsLayer {
                val away = if (moves) offset() else 0f
                val scale = 1f + min(abs(away), 1f) * 0.25f
                scaleX = scale
                scaleY = scale
                translationX = -away * size.width * 0.6f
            }
            Image(painterResource(page.photo), null, lag, contentScale = ContentScale.Crop)
            if (moves && page.clip != null) StepClip(page.clip, isCurrent && rememberInFront(), lag)
        }
        OnboardingChips(page.chips, isCurrent)
        // The play button sits over the tiles, which take no touch.
    }
}

/** A step's clip: once through as the page arrives, then still, with a button to see it again. */
@Composable
private fun StepClip(clip: Int, isPlaying: Boolean, modifier: Modifier) {
    var replay by remember { mutableIntStateOf(0) }
    var ended by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxSize()) {
        ClipPlayer(clip, isPlaying, modifier, replay = replay, fadesOut = true, onEnd = { ended = true })
        if (ended) {
            val label = stringResource(R.string.clip_play_again)
            Box(
                Modifier
                    .align(Alignment.BottomStart)
                    .padding(18.dp)
                    .size(44.dp)
                    .semantics { contentDescription = label }
                    .pressable(onClick = {
                        ended = false
                        replay++
                    })
                    .clip(CircleShape)
                    .background(PeeringColors.onInk.copy(alpha = 0.55f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.PlayArrow, null, tint = PeeringColors.ink)
            }
        }
    }
}
