package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.KeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Back, the agent's name over how freely it acts and its folder, the open chats when there are several, and the menu. */
@Composable
fun ChatTopBar(ui: ChatUi, onBack: () -> Unit, menu: ChatMenuActions, onShowChats: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) {
            Icon(AppIcons.back, contentDescription = stringResource(R.string.agents_back_to_list), tint = PeeringColors.ink)
        }
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(
                ui.agentName.ifEmpty { ui.title },
                style = PeeringText.subheadlineSemibold.copy(fontSize = 15.sp),
                color = PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val mode = ui.mode?.let { stringResource(permissionTitle(it)) }
            Text(
                middleTruncated(if (mode == null) ui.directory else "$mode · ${ui.directory}", 40),
                style = PeeringText.caption2Monospaced,
                color = PeeringColors.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (ui.openChats > 1) ChatsButton(ui.openChats, ui.otherChatWaits, onShowChats)
        if (ui.sessionID != null) ChatMenu(ui, menu)
    }
}

/** A browser's tab button: how many chats are open, with a dot when another one is waiting for an answer. */
@Composable
private fun ChatsButton(count: Int, waiting: Boolean, onClick: () -> Unit) {
    val label = stringResource(R.string.agents_chats_open, count)
    IconButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = label }) {
        Box {
            Box(
                Modifier.size(24.dp).border(1.5.dp, PeeringColors.ink.copy(alpha = 0.85f), KeyShape),
                contentAlignment = Alignment.Center,
            ) {
                Text("$count", style = PeeringText.footnote.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), color = PeeringColors.ink)
            }
            if (waiting) {
                Box(Modifier.align(Alignment.TopEnd).offset(x = 4.dp, y = (-4).dp).size(9.dp).background(PeeringColors.accent, CircleShape))
            }
        }
    }
}
