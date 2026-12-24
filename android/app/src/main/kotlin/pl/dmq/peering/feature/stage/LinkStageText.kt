package pl.dmq.peering.feature.stage

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The words and controls of the connecting and reconnecting screens: name at the top, the steps and buttons in a fixed block at the bottom, both beside the Mac on a sideways phone. */
@Composable
internal fun LinkStageText(
    title: String,
    detail: String,
    modifier: Modifier = Modifier,
    buttons: @Composable () -> Unit,
    steps: @Composable () -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val compact = MacStageLayout.isCompact(maxWidth.value, maxHeight.value)
        Column(
            Modifier
                .align(Alignment.CenterEnd)
                .fillMaxWidth(if (compact) 0.5f else 1f)
                .fillMaxHeight()
                .statusBarsPadding()
                .navigationBarsPadding()
                // The same gap as under the buttons, so they sit evenly in the corner of the screen.
                .padding(horizontal = MacStageLayout.BOTTOM_INSET_DP.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Heading(title, detail, Modifier.padding(top = if (compact) 24.dp else 56.dp))
            Spacer(Modifier.weight(1f))
            // A fixed block: the steps start at the same place however many there are, and the buttons rest on the bottom edge.
            Column(
                Modifier
                    .padding(bottom = MacStageLayout.BOTTOM_INSET_DP.dp)
                    .height((MacStageLayout.TEXT_BOTTOM_DP - MacStageLayout.BOTTOM_INSET_DP).dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(Modifier.widthIn(max = 340.dp)) { steps() }
                Spacer(Modifier.weight(1f))
                Box(Modifier.widthIn(max = 420.dp)) { buttons() }
            }
        }
    }
}

@Composable
private fun Heading(title: String, detail: String, modifier: Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Crossfade(title, animationSpec = tween(TEXT_FADE_MS), label = "linkTitle") { text ->
            Text(text, style = PeeringText.display(28f), color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        // A fixed two-line slot, so nothing below it moves when the wording changes.
        Crossfade(detail, animationSpec = tween(TEXT_FADE_MS), label = "linkDetail") { text ->
            Text(
                text = text,
                style = PeeringText.footnote,
                color = PeeringColors.ink.copy(alpha = 0.75f),
                textAlign = TextAlign.Center,
                minLines = 2,
                maxLines = 2,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

private const val TEXT_FADE_MS = 300
