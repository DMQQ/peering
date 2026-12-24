package pl.dmq.peering.session.agent.github

import pl.dmq.peering.wire.AgentGitHubPullRequest
import pl.dmq.peering.wire.AgentGitHubReport
import pl.dmq.peering.wire.AgentGitHubRun

/** Which GitHub actions the phone offers for what the computer read. */
object AgentGitHubOffer {
    private val UNSUCCESSFUL = setOf("failure", "cancelled", "timed_out", "startup_failure")

    /** What a pull request's status line says, most important first. */
    sealed class Fact {
        data object Merged : Fact()
        data object Closed : Fact()
        data object Draft : Fact()
        data object Conflicting : Fact()
        data class ChecksFailing(val count: Int) : Fact()
        data class ChecksRunning(val count: Int) : Fact()
        data object ChecksPassed : Fact()
        data object Approved : Fact()
        data object ChangesRequested : Fact()
    }

    enum class RunTone { PASSED, FAILED, RUNNING, OTHER }

    fun canCreatePullRequest(report: AgentGitHubReport): Boolean =
        report.problem == null && report.branch != null && report.pullRequest == null

    /** Failing checks are shown, not enforced: branch protection is GitHub's to apply. */
    fun canMerge(pullRequest: AgentGitHubPullRequest): Boolean =
        pullRequest.state == "OPEN" && !pullRequest.isDraft && pullRequest.mergeable == "MERGEABLE"

    fun canRerun(run: AgentGitHubRun): Boolean = run.status == "completed" && run.conclusion.orEmpty() in UNSUCCESSFUL

    fun facts(pullRequest: AgentGitHubPullRequest): List<Fact> = buildList {
        when (pullRequest.state) {
            "MERGED" -> add(Fact.Merged)
            "CLOSED" -> add(Fact.Closed)
            else -> if (pullRequest.isDraft) {
                add(Fact.Draft)
            } else if (pullRequest.mergeable == "CONFLICTING") {
                add(Fact.Conflicting)
            }
        }
        val checks = pullRequest.checks
        if (checks.failed > 0) add(Fact.ChecksFailing(checks.failed))
        if (checks.pending > 0) add(Fact.ChecksRunning(checks.pending))
        if (checks.passed > 0 && checks.failed == 0 && checks.pending == 0) add(Fact.ChecksPassed)
        when (pullRequest.reviewDecision) {
            "APPROVED" -> add(Fact.Approved)
            "CHANGES_REQUESTED" -> add(Fact.ChangesRequested)
        }
    }

    fun tone(run: AgentGitHubRun): RunTone {
        if (run.status != "completed") return RunTone.RUNNING
        if (run.conclusion == "success") return RunTone.PASSED
        return if (run.conclusion == "cancelled" || run.conclusion.orEmpty() !in UNSUCCESSFUL) RunTone.OTHER else RunTone.FAILED
    }
}
