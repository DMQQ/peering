package pl.dmq.peering.ui.kit

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What one tour step says about one control. */
data class TourStepText(val title: String, val detail: String)

/** The card of a step, below the ringed control or above it when there is no room below. */
@Composable
internal fun TourCallout(holeTop: Float, holeBottom: Float, content: @Composable () -> Unit) {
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
internal fun TourCard(step: TourStepText, number: Int, count: Int, onNext: () -> Unit, onSkip: () -> Unit) {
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
