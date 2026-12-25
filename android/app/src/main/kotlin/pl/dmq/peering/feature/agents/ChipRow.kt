package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DesktopWindows
import androidx.compose.material.icons.outlined.FactCheck
import androidx.compose.material.icons.outlined.Notes
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.FollowUp
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/**
 * The one row over the composer, there only when the last turn suggests what to do next, so a new or busy chat keeps
 * the screen. The context meter rides at its end. The row closes once a chip is chosen.
 */
@Composable
internal fun ChipRow(suggestions: List<FollowUp>, meter: ContextChip?, onChoose: (FollowUp) -> Unit, onShowUsage: () -> Unit, onWatch: (() -> Unit)? = null) {
    var chosenFrom by remember { mutableStateOf<List<FollowUp>?>(null) }
    if ((suggestions.isEmpty() && onWatch == null) || chosenFrom == suggestions && suggestions.isNotEmpty()) return
    Row(
        Modifier.fillMaxWidth().padding(start = 8.dp, end = 8.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (onWatch != null) Chip(Icons.Outlined.DesktopWindows, stringResource(R.string.followup_watch), onWatch)
            suggestions.forEach { suggestion ->
                Chip(suggestion.icon, stringResource(suggestion.title)) {
                    chosenFrom = suggestions
                    onChoose(suggestion)
                }
            }
        }
        if (meter != null) ContextBar(meter, onShowUsage)
    }
}

@Composable
private fun Chip(icon: ImageVector, title: String, onClick: () -> Unit) {
    Row(
        Modifier.heightIn(min = 30.dp).clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.06f))
            .border(1.dp, PeeringColors.ink.copy(alpha = 0.22f), PillShape).tappable(onClick).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.9f), modifier = Modifier.size(13.dp))
        Text(title, style = PeeringText.footnoteMedium.copy(fontSize = 12.5.sp), color = PeeringColors.ink.copy(alpha = 0.9f), maxLines = 1)
    }
}

private val FollowUp.icon: ImageVector get() = when (this) {
    FollowUp.REVIEW_CHANGES -> AppIcons.document
    FollowUp.RUN_TESTS -> Icons.Outlined.FactCheck
    FollowUp.SUMMARIZE_CHANGES -> Icons.Outlined.Notes
}

private val FollowUp.title: Int get() = when (this) {
    FollowUp.REVIEW_CHANGES -> R.string.followup_review
    FollowUp.RUN_TESTS -> R.string.followup_tests
    FollowUp.SUMMARIZE_CHANGES -> R.string.followup_summarize
}
