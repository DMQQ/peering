package pl.dmq.peering.feature.agents

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.selection.SelectionContainer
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.ControlTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The model's reasoning, folded away until asked for: it is the working, not the answer. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ReasoningRow(text: String, expanded: Boolean, onToggle: () -> Unit) {
    val clipboard = LocalClipboardManager.current
    var menuOpen by remember { mutableStateOf(false) }
    val turn by animateFloatAsState(if (expanded) 90f else 0f, label = "chevron")
    val shape = ControlTileShape
    Box {
        Column(
            Modifier
                .fillMaxWidth()
                .clip(shape)
                .border(1.dp, PeeringColors.ink.copy(alpha = 0.07f), shape)
                .combinedClickable(onClick = onToggle, onLongClick = { menuOpen = true })
                .animateContentSize()
                .padding(horizontal = 11.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                val tint = PeeringColors.ink.copy(alpha = 0.5f)
                Icon(AgentIcons.reasoning, contentDescription = null, tint = tint, modifier = Modifier.size(12.dp))
                Text(stringResource(R.string.agents_reasoning), style = PeeringText.footnoteMedium, color = tint)
                Icon(AppIcons.chevronRight, contentDescription = null, tint = tint, modifier = Modifier.size(12.dp).rotate(turn))
            }
            if (expanded) {
                SelectionContainer { Text(text, style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.55f)) }
            }
        }
        PeeringMenu(menuOpen, { menuOpen = false }) {
            PeeringMenuItem(stringResource(R.string.agents_copy), icon = AppIcons.copy, onClick = {
                menuOpen = false
                clipboard.setText(AnnotatedString(text))
            })
        }
    }
}
