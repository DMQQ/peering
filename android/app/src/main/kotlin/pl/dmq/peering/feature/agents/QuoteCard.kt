package pl.dmq.peering.feature.agents

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

private const val COLLAPSED_LINES = 4

/** A passage quoted in a message, on a card of its own above the words said about it. [onRemove] while it waits in the composer. */
@Composable
fun QuoteCard(text: String, modifier: Modifier = Modifier, onRemove: (() -> Unit)? = null) {
    var expanded by remember { mutableStateOf(false) }
    val spoken = stringResource(R.string.agents_quoted, text)
    Row(
        modifier
            .clip(peeringShapes.extraSmall)
            .background(PeeringColors.ink.copy(alpha = 0.07f))
            .clickable { expanded = !expanded }
            .animateContentSize()
            .padding(horizontal = 12.dp, vertical = 9.dp)
            .semantics(mergeDescendants = true) { contentDescription = spoken },
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(AgentIcons.quote, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.45f), modifier = Modifier.padding(top = 3.dp).size(13.dp))
        Text(
            text,
            style = PeeringText.footnote.copy(fontSize = 13.5.sp, lineHeight = 19.sp),
            color = PeeringColors.ink.copy(alpha = 0.7f),
            maxLines = if (expanded) Int.MAX_VALUE else COLLAPSED_LINES,
            overflow = TextOverflow.Ellipsis,
            modifier = if (onRemove != null) Modifier.weight(1f) else Modifier.weight(1f, fill = false),
        )
        if (onRemove != null) {
            Box(
                Modifier.size(22.dp).clickable(role = Role.Button, onClickLabel = stringResource(R.string.agents_quote_remove), onClick = onRemove),
                contentAlignment = Alignment.Center,
            ) {
                Icon(AppIcons.close, contentDescription = stringResource(R.string.agents_quote_remove), tint = PeeringColors.ink.copy(alpha = 0.7f), modifier = Modifier.size(12.dp))
            }
        }
    }
}
