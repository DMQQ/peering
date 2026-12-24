package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.ChipKeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Escape, Tab, Delete and Return on the left, the arrows on the right: what a phone keyboard cannot send. */
@Composable
internal fun ArrowCluster(actions: ShortcutsActions) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PanelKey(SessionIcons.escape, stringResource(R.string.remote_key_escape), caption = "esc") { actions.onKey(ESCAPE, 0L) }
                PanelKey(SessionIcons.tab, stringResource(R.string.remote_key_tab), caption = stringResource(R.string.shortcuts_panel_tab)) { actions.onKey(TAB, 0L) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PanelKey(SessionIcons.delete, stringResource(R.string.remote_key_delete), stringResource(R.string.shortcuts_panel_delete), onClick = actions.onDelete)
                PanelKey(SessionIcons.enter, stringResource(R.string.remote_key_enter), stringResource(R.string.shortcuts_panel_return), onClick = actions.onEnter)
            }
        }
        Spacer(Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            PanelKey(SessionIcons.up, stringResource(R.string.remote_arrow_up)) { actions.onKey(UP, 0L) }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PanelKey(SessionIcons.left, stringResource(R.string.remote_arrow_left)) { actions.onKey(LEFT, 0L) }
                PanelKey(SessionIcons.down, stringResource(R.string.remote_arrow_down)) { actions.onKey(DOWN, 0L) }
                PanelKey(SessionIcons.right, stringResource(R.string.remote_arrow_right)) { actions.onKey(RIGHT, 0L) }
            }
        }
    }
}

@Composable
private fun PanelKey(icon: ImageVector, label: String, caption: String? = null, onClick: () -> Unit) {
    val width: Dp = if (caption == null) 52.dp else 64.dp
    Column(
        Modifier
            .size(width = width, height = 40.dp)
            .clip(ChipKeyShape)
            .background(PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(onClick)
            .semantics { contentDescription = label },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(if (caption == null) 20.dp else 16.dp))
        if (caption != null) Text(caption, style = PeeringText.caption2.copy(fontSize = 9.sp, lineHeight = 11.sp), color = PeeringColors.ink.copy(alpha = 0.7f), maxLines = 1)
    }
}
