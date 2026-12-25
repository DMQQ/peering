package pl.dmq.peering.feature.agents.github

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.IconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.fragment.app.FragmentActivity
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.session.agent.github.AgentGitHubState
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.wiring.DeviceUnlock
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentGitHubMergeMethod

/**
 * The chat's branch on GitHub, read and acted on through the computer's own `gh`. Every action is confirmed, then asks
 * for the device's unlock; a device with none set up has only the confirmation.
 */
@Composable
fun GitHubSheet(port: AgentsPort, sessionID: String, onDismiss: () -> Unit) {
    val all by port.github.collectAsState()
    val state = all[sessionID] ?: AgentGitHubState()
    var pending by remember { mutableStateOf<AgentGitHubAction?>(null) }
    val context = LocalContext.current
    val reason = stringResource(R.string.agents_gh_authenticate)
    LaunchedEffect(sessionID) { port.loadGitHub(sessionID) }
    PeeringSheet(onDismiss = onDismiss, scrollable = true) {
        Column(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Header(onDismiss) { port.loadGitHub(sessionID) }
            state.result?.let { ResultCard(it) }
            val report = state.report
            val problem = report?.problem
            when {
                report == null -> CircularProgressIndicator(
                    color = PeeringColors.ink.copy(alpha = 0.7f),
                    strokeWidth = 2.dp,
                    modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 40.dp),
                )
                problem != null -> GitHubCard { Text(problem, style = PeeringText.subheadline, color = PeeringColors.muted) }
                else -> {
                    PullRequestCard(report, state.busy) { pending = it }
                    if (report.runs.isNotEmpty()) RunsCard(report.runs, state.busy) { pending = it }
                }
            }
        }
    }
    pending?.let { action ->
        fun perform() = port.performGitHub(sessionID, action)
        PeeringAlert(
            title = "GitHub",
            message = confirmation(action),
            confirm = stringResource(confirmButton(action)),
            onConfirm = {
                pending = null
                val activity = context as? FragmentActivity
                if (activity != null && DeviceUnlock.isAvailable(context)) {
                    DeviceUnlock.prompt(activity, reason) { allowed -> if (allowed) perform() }
                } else {
                    perform()
                }
            },
            cancel = stringResource(R.string.agents_cancel),
            onCancel = { pending = null },
        )
    }
}

@Composable
private fun Header(onClose: () -> Unit, onRefresh: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onClose) {
            Icon(AppIcons.close, contentDescription = stringResource(R.string.agents_gh_close), tint = PeeringColors.ink)
        }
        Text("GitHub", style = PeeringText.headline, color = PeeringColors.ink, modifier = Modifier.weight(1f))
        IconButton(onClick = onRefresh) {
            Icon(AppIcons.refresh, contentDescription = stringResource(R.string.agents_gh_refresh), tint = PeeringColors.ink)
        }
    }
}

@Composable
private fun confirmation(action: AgentGitHubAction): String = when (action) {
    is AgentGitHubAction.Merge -> stringResource(R.string.agents_gh_confirm_merge, action.number, methodName(action.method))
    is AgentGitHubAction.CreatePullRequest -> stringResource(R.string.agents_gh_confirm_open)
    is AgentGitHubAction.RerunFailedJobs -> stringResource(R.string.agents_gh_confirm_rerun)
}

private fun confirmButton(action: AgentGitHubAction): Int = when (action) {
    is AgentGitHubAction.Merge -> R.string.agents_gh_merge
    is AgentGitHubAction.CreatePullRequest -> R.string.agents_gh_open_pr_button
    is AgentGitHubAction.RerunFailedJobs -> R.string.agents_gh_rerun
}

@Composable
internal fun methodName(method: AgentGitHubMergeMethod): String = stringResource(
    when (method) {
        AgentGitHubMergeMethod.SQUASH -> R.string.agents_gh_squash
        AgentGitHubMergeMethod.MERGE -> R.string.agents_gh_merge
        AgentGitHubMergeMethod.REBASE -> R.string.agents_gh_rebase
    },
)
