package pl.dmq.peering.wire

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

/**
 * Requests an authenticated client sends for an agent chat session.
 */
@Serializable(with = AgentRequestSerializer::class)
sealed class AgentRequest {
    @Serializable
    data object ListSessions : AgentRequest()

    @Serializable
    data class History(val sessionID: String, val since: Long) : AgentRequest()

    @Serializable
    data class Start(val agentID: String, val directory: String? = null) : AgentRequest()

    @Serializable
    data class Prompt(val sessionID: String, val text: String) : AgentRequest()

    /** A second answer for the same [approvalID] is ignored by the Mac. */
    @Serializable
    data class Approval(
        val sessionID: String,
        val approvalID: String,
        val decision: AgentApprovalDecision,
    ) : AgentRequest()

    @Serializable
    data class Interrupt(val sessionID: String) : AgentRequest()

    @Serializable
    data class SetModel(val sessionID: String, val model: String? = null) : AgentRequest()

    @Serializable
    data class SetPermissionMode(val sessionID: String, val mode: AgentPermissionMode) : AgentRequest()

    @Serializable
    data class Close(val sessionID: String) : AgentRequest()

    @Serializable
    data class Browse(val path: String? = null) : AgentRequest()

    @Serializable
    data class Changes(val sessionID: String) : AgentRequest()

    @Serializable
    data class Commit(
        val sessionID: String,
        val paths: List<String>,
        val message: String,
    ) : AgentRequest()

    @Serializable
    data class Push(val sessionID: String) : AgentRequest()

    @Serializable
    data object ListResumable : AgentRequest()

    @Serializable
    data class Resume(val agentID: String, val cliSessionID: String) : AgentRequest()

    @Serializable
    data class Pause(val sessionID: String) : AgentRequest()

    @Serializable
    data object ListRoutines : AgentRequest()

    /** Adds the routine, or replaces the one with its id. */
    @Serializable
    data class SaveRoutine(@SerialName("_0") val routine: AgentRoutine) : AgentRequest()

    @Serializable
    data class DeleteRoutine(val id: String) : AgentRequest()

    @Serializable
    data class RunRoutineNow(val id: String) : AgentRequest()

    /** Sent at once when the chat is idle, otherwise held by the Mac until the turn ends. */
    @Serializable
    data class Queue(val sessionID: String, val text: String) : AgentRequest()

    /** [text] is what the phone saw at [index], since the queue may have shifted by the time this arrives. */
    @Serializable
    data class Unqueue(val sessionID: String, val index: Int, val text: String) : AgentRequest()

    /** A null [cap] clears the chat's cap. */
    @Serializable
    data class SetSpendingCap(val sessionID: String, val cap: AgentSpendingCap? = null) : AgentRequest()

    /** Sends on the next message a cap held back. */
    @Serializable
    data class ReleaseHeld(val sessionID: String) : AgentRequest()

    /** Whether this phone wants a push for approvals and questions only, not for finished turns. */
    @Serializable
    data class SetAlertPreference(val decisionsOnly: Boolean) : AgentRequest()

    /** Allows a plan; with [acceptEditsForTurn] edits then go through unasked until the turn ends. */
    @Serializable
    data class ApprovePlan(val sessionID: String, val approvalID: String, val acceptEditsForTurn: Boolean) : AgentRequest()

    /** The end of a resumable conversation, to look at without continuing it. */
    @Serializable
    data class PeekResumable(val cliSessionID: String) : AgentRequest()

    /** The folder's branch on GitHub. */
    @Serializable
    data class GitHub(val sessionID: String) : AgentRequest()

    @Serializable
    data class GitHubAction(val sessionID: String, val action: AgentGitHubAction) : AgentRequest()

    fun toJson(): String = WireJson.encodeToString(AgentRequestSerializer, this)

    companion object {
        /** A cap with neither limit clears the chat's cap, as none does. */
        fun spendingCap(sessionID: String, cap: AgentSpendingCap?): SetSpendingCap =
            SetSpendingCap(sessionID, cap?.takeUnless { it.isEmpty })

        fun parse(text: String): AgentRequest = WireJson.decodeFromString(AgentRequestSerializer, text)
    }
}

internal object AgentRequestSerializer : SwiftCaseSerializer<AgentRequest>() {
    private val cases: List<UnionCase<AgentRequest>> = listOf(
        unionCase<AgentRequest, AgentRequest.ListSessions>("list"),
        unionCase<AgentRequest, AgentRequest.History>("history"),
        unionCase<AgentRequest, AgentRequest.Start>("start"),
        unionCase<AgentRequest, AgentRequest.Prompt>("prompt"),
        unionCase<AgentRequest, AgentRequest.Approval>("approval"),
        unionCase<AgentRequest, AgentRequest.Interrupt>("interrupt"),
        unionCase<AgentRequest, AgentRequest.SetModel>("setModel"),
        unionCase<AgentRequest, AgentRequest.SetPermissionMode>("setPermissionMode"),
        unionCase<AgentRequest, AgentRequest.Close>("close"),
        unionCase<AgentRequest, AgentRequest.Browse>("browse"),
        unionCase<AgentRequest, AgentRequest.Changes>("changes"),
        unionCase<AgentRequest, AgentRequest.Commit>("commit"),
        unionCase<AgentRequest, AgentRequest.Push>("push"),
        unionCase<AgentRequest, AgentRequest.ListResumable>("listResumable"),
        unionCase<AgentRequest, AgentRequest.Resume>("resume"),
        unionCase<AgentRequest, AgentRequest.Pause>("pause"),
        unionCase<AgentRequest, AgentRequest.ListRoutines>("listRoutines"),
        unionCase<AgentRequest, AgentRequest.SaveRoutine>("saveRoutine"),
        unionCase<AgentRequest, AgentRequest.DeleteRoutine>("deleteRoutine"),
        unionCase<AgentRequest, AgentRequest.RunRoutineNow>("runRoutineNow"),
        unionCase<AgentRequest, AgentRequest.Queue>("queue"),
        unionCase<AgentRequest, AgentRequest.Unqueue>("unqueue"),
        unionCase<AgentRequest, AgentRequest.SetSpendingCap>("setSpendingCap"),
        unionCase<AgentRequest, AgentRequest.ReleaseHeld>("releaseHeld"),
        unionCase<AgentRequest, AgentRequest.SetAlertPreference>("setAlertPreference"),
        unionCase<AgentRequest, AgentRequest.ApprovePlan>("approvePlan"),
        unionCase<AgentRequest, AgentRequest.PeekResumable>("peekResumable"),
        unionCase<AgentRequest, AgentRequest.GitHub>("github"),
        unionCase<AgentRequest, AgentRequest.GitHubAction>("githubAction"),
    )

    override fun encodeCase(value: AgentRequest): JsonObject = encodeUnion(cases, value)

    override fun decodeCase(json: JsonObject): AgentRequest = decodeUnion(cases, json)
}
