package pl.dmq.peering.feature.agents.review

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.background
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.changes.DiffCounts
import pl.dmq.peering.feature.agents.changes.kindMarker
import pl.dmq.peering.session.agent.changes.ReviewFile
import pl.dmq.peering.session.agent.changes.ReviewGroup
import pl.dmq.peering.session.agent.changes.ReviewSendPlan
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

@Composable
internal fun GroupHeader(group: ReviewGroup, comments: Int, onSend: () -> Unit) {
    val dim = if (group.status == ReviewGroup.Status.UNREACHABLE) 0.55f else 1f
    Column(Modifier.fillMaxWidth().alpha(dim).padding(top = 18.dp, bottom = 6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(group.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                val folder = group.directory.substringAfterLast('/')
                if (folder.isNotEmpty()) Text(folder, style = PeeringText.caption, color = PeeringColors.muted, maxLines = 1)
            }
            if (comments > 0) {
                TextButton(onClick = onSend) { Text(stringResource(R.string.rv_group_send, comments), color = PeeringColors.ink) }
            }
        }
        val note = when (group.status) {
            ReviewGroup.Status.UNKNOWN -> R.string.rv_not_checked
            ReviewGroup.Status.CHECKING -> R.string.changes_waiting
            ReviewGroup.Status.UNREACHABLE -> R.string.rv_unreachable_list
            ReviewGroup.Status.CURRENT, ReviewGroup.Status.NOT_REPOSITORY -> null
        }
        if (note != null) Text(stringResource(note), style = PeeringText.caption, color = PeeringColors.muted)
    }
}

@Composable
internal fun ReviewFileRow(entry: ReviewFile, comments: Int, selected: Boolean, dim: Float, onSelect: () -> Unit, onOpen: () -> Unit) {
    Row(Modifier.fillMaxWidth().alpha(if (entry.reviewed) 0.5f * dim else dim), verticalAlignment = Alignment.CenterVertically) {
        Checkbox(checked = selected, onCheckedChange = { onSelect() })
        Row(Modifier.weight(1f).tappable(onOpen).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(kindMarker(entry.file.kind), style = PeeringText.caption.copy(fontWeight = FontWeight.Bold), color = PeeringColors.muted)
            Column(Modifier.weight(1f)) {
                Text(entry.path.substringAfterLast('/'), style = PeeringText.subheadlineMedium, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                val folder = entry.path.substringBeforeLast('/', "")
                if (folder.isNotEmpty()) Text(folder, style = PeeringText.caption2Monospaced, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (comments > 0) Text("$comments", style = PeeringText.caption.copy(fontWeight = FontWeight.Bold), color = PeeringColors.accent)
            if (entry.reviewed) Text(stringResource(R.string.rv_reviewed), style = PeeringText.caption, color = PeeringColors.muted)
            DiffCounts(entry.file.added, entry.file.removed)
        }
    }
    HorizontalDivider(color = PeeringColors.hairline)
}

/** "Send all issues", confirmed with what goes to which chat. */
@Composable
internal fun SendAllButton(inbox: ReviewInbox, commentCount: Int) {
    var confirming by remember { mutableStateOf<ReviewSendPlan?>(null) }
    val words = reviewPromptWords()
    val plan = ReviewSendPlan.of(inbox.chatsWithComments(), words)
    if (commentCount > 0 && plan.commentCount > 0) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp).height(48.dp).clip(PillShape)
                .background(PeeringColors.accent).tappable({ confirming = plan }),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            Text(stringResource(R.string.rv_send_all, plan.commentCount), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        }
    }
    confirming?.let { asked ->
        val lines = asked.items.map { stringResource(R.string.rv_n_to_chat, it.commentCount, it.title) }
        PeeringAlert(
            title = stringResource(R.string.rv_send_all_title),
            message = lines.joinToString("\n"),
            confirm = stringResource(R.string.rv_send_n_comments, asked.commentCount),
            onConfirm = {
                inbox.send(asked)
                confirming = null
            },
            cancel = stringResource(R.string.agents_cancel),
            onCancel = { confirming = null },
        )
    }
}
