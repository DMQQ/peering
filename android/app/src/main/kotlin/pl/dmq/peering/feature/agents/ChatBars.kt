package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** A stopped chat opens to read. Nothing on the computer starts, and no tokens are spent re-reading it, until this is tapped. */
@Composable
internal fun PausedBar(onContinue: () -> Unit) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        BlueCapsule(AgentIcons.resume, stringResource(R.string.agents_continue_chat), onContinue)
        Text(stringResource(R.string.agents_continue_cost), style = PeeringText.caption, color = PeeringColors.muted, textAlign = TextAlign.Center)
    }
}

/** The conversation stays readable above; the way forward is a new chat that starts from a recap of it. */
@Composable
internal fun ExpiredBar(onNewChat: () -> Unit) {
    BlueCapsule(AgentIcons.forward, stringResource(R.string.agents_continue_new), onNewChat)
}

@Composable
private fun BlueCapsule(icon: ImageVector, title: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().height(48.dp).clip(PillShape).background(PeeringColors.accent).tappable(onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        Icon(icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
        Text(title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
    }
}
