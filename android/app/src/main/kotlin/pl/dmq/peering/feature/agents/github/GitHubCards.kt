package pl.dmq.peering.feature.agents.github

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.session.agent.github.AgentGitHubOffer
import pl.dmq.peering.session.agent.github.AgentGitHubOffer.Fact
import pl.dmq.peering.session.agent.github.AgentGitHubOffer.RunTone
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.StatusCardShape
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentGitHubMergeMethod
import pl.dmq.peering.wire.AgentGitHubPullRequest
import pl.dmq.peering.wire.AgentGitHubReport
import pl.dmq.peering.wire.AgentGitHubResult
import pl.dmq.peering.wire.AgentGitHubRun

@Composable
internal fun GitHubCard(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(StatusCardShape).background(PeeringColors.ink.copy(alpha = 0.07f)).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

@Composable
internal fun ResultCard(result: AgentGitHubResult) {
    GitHubCard {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(if (result.succeeded) AppIcons.checkCircle else AppIcons.warning, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
            Text(stringResource(if (result.succeeded) R.string.agents_gh_done else R.string.agents_gh_failed), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        }
        SelectionContainer {
            Text(result.message, style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.ink.copy(alpha = 0.7f))
        }
    }
}

@Composable
internal fun PullRequestCard(report: AgentGitHubReport, busy: AgentGitHubAction?, ask: (AgentGitHubAction) -> Unit) {
    var method by remember { mutableStateOf(AgentGitHubMergeMethod.SQUASH) }
    GitHubCard {
        val pullRequest = report.pullRequest
        if (pullRequest == null) {
            val branch = report.branch
            Text(
                if (branch != null) stringResource(R.string.agents_gh_no_pr_branch, branch) else stringResource(R.string.agents_gh_no_pr),
                style = PeeringText.subheadline,
                color = PeeringColors.muted,
            )
            if (AgentGitHubOffer.canCreatePullRequest(report)) {
                ActionButton(stringResource(R.string.agents_gh_open_pr), AgentGitHubAction.CreatePullRequest(draft = false), busy, ask)
            }
        } else {
            Title(pullRequest)
            Text(statusLine(pullRequest), style = PeeringText.subheadline, color = PeeringColors.muted)
            if (AgentGitHubOffer.canMerge(pullRequest)) {
                MethodPicker(method) { method = it }
                ActionButton(stringResource(R.string.agents_gh_merge), AgentGitHubAction.Merge(pullRequest.number, pullRequest.headCommit, method), busy, ask)
            }
        }
    }
}

@Composable
private fun Title(pullRequest: AgentGitHubPullRequest) {
    val open = opener(pullRequest.url)
    Text("#${pullRequest.number} ${pullRequest.title}", style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, modifier = Modifier.clickable(onClick = open))
}

/** Only an https address is opened: the text comes from the computer. */
@Composable
private fun opener(address: String): () -> Unit {
    val links = LocalUriHandler.current
    return { if (address.startsWith("https://")) links.openUri(address) }
}

@Composable
private fun statusLine(pullRequest: AgentGitHubPullRequest): String {
    val parts = AgentGitHubOffer.facts(pullRequest).map { fact ->
        when (fact) {
            Fact.Merged -> stringResource(R.string.agents_gh_merged)
            Fact.Closed -> stringResource(R.string.agents_gh_closed)
            Fact.Draft -> stringResource(R.string.agents_gh_draft)
            Fact.Conflicting -> stringResource(R.string.agents_gh_conflicts)
            is Fact.ChecksFailing -> stringResource(R.string.agents_gh_checks_failing, fact.count)
            is Fact.ChecksRunning -> stringResource(R.string.agents_gh_checks_running, fact.count)
            Fact.ChecksPassed -> stringResource(R.string.agents_gh_checks_passed)
            Fact.Approved -> stringResource(R.string.agents_gh_approved)
            Fact.ChangesRequested -> stringResource(R.string.agents_gh_changes_requested)
        }
    }
    return if (parts.isEmpty()) stringResource(R.string.agents_gh_open) else parts.joinToString(" · ")
}

@Composable
private fun MethodPicker(selected: AgentGitHubMergeMethod, choose: (AgentGitHubMergeMethod) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.07f)).padding(3.dp)) {
        AgentGitHubMergeMethod.entries.forEach { method ->
            val active = method == selected
            Text(
                methodName(method),
                style = PeeringText.footnoteMedium.copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center),
                color = if (active) PeeringColors.onInk else PeeringColors.ink,
                modifier = Modifier.weight(1f).clip(PillShape).background(if (active) PeeringColors.ink else PeeringColors.ink.copy(alpha = 0f))
                    .clickable(role = Role.RadioButton) { choose(method) }.padding(vertical = 7.dp),
            )
        }
    }
}

@Composable
private fun ActionButton(title: String, action: AgentGitHubAction, busy: AgentGitHubAction?, ask: (AgentGitHubAction) -> Unit) {
    val running = busy == action
    val enabled = busy == null || running
    Row(
        Modifier.fillMaxWidth().height(48.dp).clip(PillShape).background(PeeringColors.accent.copy(alpha = if (enabled) 1f else 0.4f))
            .clickable(enabled = busy == null, role = Role.Button) { ask(action) },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        if (running) CircularProgressIndicator(color = PeeringColors.ink, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
        Text(title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
    }
}

@Composable
internal fun RunsCard(runs: List<AgentGitHubRun>, busy: AgentGitHubAction?, ask: (AgentGitHubAction) -> Unit) {
    GitHubCard {
        Text(stringResource(R.string.agents_gh_runs), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        runs.forEach { run ->
            val tone = AgentGitHubOffer.tone(run)
            val open = opener(run.url)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                val icon = when (tone) {
                    RunTone.PASSED -> AppIcons.checkCircle
                    RunTone.FAILED -> AppIcons.close
                    RunTone.RUNNING -> AgentIcons.clock
                    RunTone.OTHER -> AgentIcons.denied
                }
                Icon(icon, contentDescription = null, tint = if (tone == RunTone.FAILED) PeeringColors.danger else PeeringColors.ink, modifier = Modifier.size(18.dp))
                Column(Modifier.weight(1f).clickable(onClick = open), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(run.name, style = PeeringText.subheadlineMedium, color = PeeringColors.ink)
                    Text(run.title, style = PeeringText.caption.copy(fontSize = 12.sp), color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (AgentGitHubOffer.canRerun(run)) {
                    TextButton(onClick = { ask(AgentGitHubAction.RerunFailedJobs(run.id)) }, enabled = busy == null) {
                        Text(stringResource(R.string.agents_gh_rerun_failed), style = PeeringText.captionSemibold, color = PeeringColors.accent)
                    }
                }
            }
        }
    }
}
