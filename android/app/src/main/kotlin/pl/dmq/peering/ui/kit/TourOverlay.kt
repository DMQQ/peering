package pl.dmq.peering.ui.kit

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What one tour step says about one control. */
data class TourStepText(val title: String, val detail: String)

/** One step over its screen: the dim with a ring round [hole] (root pixels) and the card beside it. A tap on the dim moves on. */
@Composable
internal fun TourOverlay(hole: Rect, step: TourStepText, number: Int, count: Int, onNext: () -> Unit, onSkip: () -> Unit, modifier: Modifier = Modifier) {
    var origin by remember { mutableStateOf(Offset.Zero) }
    Box(modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInRoot() }) {
        val local = hole.translate(-origin)
        Spotlight(local, onNext)
        TourCallout(local.top, local.bottom) { TourCard(step, number, count, onNext, onSkip) }
    }
}

/** The card of a step, below the ringed control or above it when there is no room below. */
@Composable
private fun TourCallout(holeTop: Float, holeBottom: Float, content: @Composable () -> Unit) {
    Layout(content = content) { measurables, constraints ->
        val margin = 16.dp.roundToPx()
        val gap = 12.dp.roundToPx()
        val width = minOf(constraints.maxWidth - 2 * margin, 340.dp.roundToPx())
        val card = measurables.first().measure(Constraints.fixedWidth(width))
        val below = holeBottom.toInt() + gap
        val y = if (below + card.height <= constraints.maxHeight - margin) below else holeTop.toInt() - gap - card.height
        layout(constraints.maxWidth, constraints.maxHeight) {
            card.place((constraints.maxWidth - width) / 2, y.coerceAtLeast(margin))
        }
    }
}

@Composable
private fun TourCard(step: TourStepText, number: Int, count: Int, onNext: () -> Unit, onSkip: () -> Unit) {
    Column(
        // Claims taps on the card, or a gap between its lines would move the tour on.
        Modifier.clip(peeringShapes.large).background(PeeringColors.backdrop).background(PeeringColors.surface).pointerInput(step) { detectTapGestures() }.padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(Modifier.fillMaxWidth()) {
            Text(step.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.coach_progress, number, count), style = PeeringText.caption, color = PeeringColors.tertiary)
        }
        Text(step.detail, style = PeeringText.caption, color = PeeringColors.muted)
        Row(Modifier.fillMaxWidth().padding(top = 2.dp)) {
            Text(
                stringResource(R.string.coach_skip),
                style = PeeringText.captionSemibold,
                color = PeeringColors.muted,
                modifier = Modifier.tappable(onSkip).padding(vertical = 7.dp),
            )
            Spacer(Modifier.weight(1f))
            Text(
                stringResource(if (number == count) R.string.coach_done else R.string.coach_next),
                style = PeeringText.captionSemibold,
                color = PeeringColors.ink,
                modifier = Modifier.tappable(onNext).clip(peeringShapes.large).background(PeeringColors.accent).padding(horizontal = 16.dp, vertical = 7.dp),
            )
        }
    }
}

@Composable
private fun Spotlight(hole: Rect, onTap: () -> Unit) {
    Canvas(Modifier.fillMaxSize().pointerInput(onTap) { detectTapGestures { onTap() } }) {
        val ring = hole.inflate(6.dp.toPx())
        val corner = CornerRadius(18.dp.toPx())
        val dim = Path().apply {
            fillType = PathFillType.EvenOdd
            addRect(Rect(Offset.Zero, size))
            addRoundRect(RoundRect(ring, corner))
        }
        drawPath(dim, PeeringColors.backdrop.copy(alpha = 0.84f))
        drawRoundRect(PeeringColors.ink, ring.topLeft, ring.size, corner, style = Stroke(2.dp.toPx()))
    }
}
