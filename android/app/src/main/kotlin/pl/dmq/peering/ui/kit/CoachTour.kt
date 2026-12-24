package pl.dmq.peering.ui.kit

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes

class CoachStep(val title: String, val detail: String, val number: Int, val count: Int)

/** A dim with a ring round [hole] (root pixels) and a card away from it. A tap on the dim moves on. */
@Composable
fun CoachTour(step: CoachStep, hole: Rect, onNext: () -> Unit, onSkip: () -> Unit) {
    val next by rememberUpdatedState(onNext)
    Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { next() } }) {
        Canvas(Modifier.fillMaxSize()) {
            val ring = hole.inflate(6.dp.toPx())
            val radius = CornerRadius(18.dp.toPx())
            val cut = Path().apply { addRoundRect(RoundRect(ring, radius)) }
            clipPath(cut, ClipOp.Difference) { drawRect(PeeringColors.onInk.copy(alpha = 0.84f)) }
            // White rather than the accent: blue means on in this app, and a ring says look here.
            drawRoundRect(PeeringColors.ink, ring.topLeft, ring.size, radius, style = Stroke(2.dp.toPx()))
        }
        BoxWithHole(hole) { CoachCard(step, onNext, onSkip) }
    }
}

/** The card goes to whichever half of the screen the control is not in. */
@Composable
private fun BoxWithHole(hole: Rect, content: @Composable () -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val below = hole.center.y < constraints.maxHeight / 2
        Box(Modifier.align(if (below) Alignment.BottomCenter else Alignment.TopCenter).padding(horizontal = 24.dp, vertical = 96.dp)) {
            content()
        }
    }
}

@Composable
private fun CoachCard(step: CoachStep, onNext: () -> Unit, onSkip: () -> Unit) {
    Column(
        Modifier.widthIn(max = 320.dp).fillMaxWidth().background(PeeringColors.containerHighest, peeringShapes.large).blockTouches().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(step.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.tour_count, step.number, step.count), style = PeeringText.caption2, color = PeeringColors.tertiary)
        }
        Text(step.detail, style = PeeringText.caption, color = PeeringColors.muted)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.tour_skip), style = PeeringText.captionSemibold, color = PeeringColors.muted, modifier = Modifier.tappable(onSkip).padding(8.dp))
            Spacer(Modifier.weight(1f))
            Text(
                stringResource(if (step.number == step.count) R.string.tour_done else R.string.tour_next),
                style = PeeringText.captionSemibold,
                color = PeeringColors.ink,
                modifier = Modifier.background(PeeringColors.accent, PillShape).tappable(onNext).padding(horizontal = 16.dp, vertical = 8.dp),
            )
        }
    }
}
