package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.PeeringSheet

/** What the agent is asking, over the chat: a command to allow or deny, or questions with options. */
@Composable
internal fun ApprovalSheet(presenter: ApprovalPresenter, onDismiss: () -> Unit) {
    val ui by presenter.ui.collectAsState()
    PeeringSheet(onDismiss = onDismiss, scrollable = true) {
        Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            ApprovalHeader(ui)
            ApprovalRequest(ui)
            ApprovalAnswers(ui, presenter)
        }
    }
}
