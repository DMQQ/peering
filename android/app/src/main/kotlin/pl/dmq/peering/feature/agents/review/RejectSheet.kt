package pl.dmq.peering.feature.agents.review

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.changes.ReviewRejection
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Asks why the files are going back, so the agent gets the reason with the list rather than guessing at it. */
@Composable
internal fun RejectSheet(plan: ReviewRejection, onSend: (reason: String) -> Unit, onDismiss: () -> Unit) {
    var reason by remember { mutableStateOf("") }
    PeeringSheet(onDismiss = onDismiss, title = stringResource(R.string.rv_send_back), scrollable = true) {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            val lines = plan.items.map { pluralStringResource(R.plurals.rv_file_count, it.paths.size, it.paths.size, it.title) }
            Text(lines.joinToString("\n"), style = PeeringText.footnote, color = PeeringColors.muted)
            PeeringTextField(reason, { reason = it }, label = stringResource(R.string.rv_why_field), modifier = Modifier.fillMaxWidth(), singleLine = false)
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.agents_cancel), color = PeeringColors.accent) }
                TextButton(onClick = { onSend(reason) }) {
                    Text(pluralStringResource(R.plurals.rv_send_back_n, plan.fileCount, plan.fileCount), color = PeeringColors.accent)
                }
            }
        }
    }
}
