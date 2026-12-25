package pl.dmq.peering.feature.agents.review

import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors

/** Marks the file on screen reviewed, or takes the mark off; absent for a file that is not in the queue. */
@Composable
internal fun ReviewedToggle(inbox: ReviewInbox, chatId: String, path: String) {
    val queue by inbox.queue.collectAsState()
    val entry = queue.groups.firstOrNull { it.chatId == chatId }?.files?.firstOrNull { it.path == path } ?: return
    IconButton(onClick = { inbox.setReviewed(chatId, entry.file, !entry.reviewed) }) {
        Icon(
            if (entry.reviewed) AppIcons.checkCircleFilled else AppIcons.checkCircle,
            contentDescription = stringResource(R.string.rv_reviewed),
            tint = if (entry.reviewed) PeeringColors.accent else PeeringColors.ink,
        )
    }
}
