package pl.dmq.peering.wire

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

/** A session folder's branch as GitHub sees it. States stay strings as GitHub spells them, so a new one still decodes. */
@Serializable
data class AgentGitHubReport(
    /** Why nothing could be read; null when the read worked, even with no pull request. */
    val problem: String? = null,
    val branch: String? = null,
    val pullRequest: AgentGitHubPullRequest? = null,
    /** The branch's latest workflow runs, newest first. */
    val runs: List<AgentGitHubRun>,
)

@Serializable
data class AgentGitHubPullRequest(
    val number: Int,
    val title: String,
    val url: String,
    val state: String,
    val isDraft: Boolean,
    val mergeable: String,
    val reviewDecision: String? = null,
    /** The commit the phone saw; a merge names it so the Mac refuses one the branch has moved past. */
    val headCommit: String,
    val checks: AgentGitHubChecks,
)

@Serializable
data class AgentGitHubChecks(val passed: Int, val failed: Int, val pending: Int)

@Serializable
data class AgentGitHubRun(
    val id: Long,
    val name: String,
    val title: String,
    val status: String,
    val conclusion: String? = null,
    val url: String,
)

@Serializable
enum class AgentGitHubMergeMethod {
    @SerialName("squash") SQUASH,

    @SerialName("merge") MERGE,

    @SerialName("rebase") REBASE,
}

/** What the phone may ask the Mac's `gh` to do. */
@Serializable(with = AgentGitHubActionSerializer::class)
sealed class AgentGitHubAction {
    @Serializable
    data class CreatePullRequest(val draft: Boolean) : AgentGitHubAction()

    @Serializable
    data class Merge(val number: Int, val headCommit: String, val method: AgentGitHubMergeMethod) : AgentGitHubAction()

    @Serializable
    data class RerunFailedJobs(val runID: Long) : AgentGitHubAction()
}

internal object AgentGitHubActionSerializer : SwiftCaseSerializer<AgentGitHubAction>() {
    private val cases: List<UnionCase<AgentGitHubAction>> = listOf(
        unionCase<AgentGitHubAction, AgentGitHubAction.CreatePullRequest>("createPullRequest"),
        unionCase<AgentGitHubAction, AgentGitHubAction.Merge>("merge"),
        unionCase<AgentGitHubAction, AgentGitHubAction.RerunFailedJobs>("rerunFailedJobs"),
    )

    override fun encodeCase(value: AgentGitHubAction): JsonObject = encodeUnion(cases, value)

    override fun decodeCase(json: JsonObject): AgentGitHubAction = decodeUnion(cases, json)
}

@Serializable
data class AgentGitHubResult(val action: AgentGitHubAction, val succeeded: Boolean, val message: String)
