package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.session.agent.AgentChat
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.ApprovalAnswer
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.session.agent.github.AgentGitHubByChat
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentPermissionMode
import pl.dmq.peering.wire.AgentResumableSession
import pl.dmq.peering.wire.AgentRoutine
import pl.dmq.peering.wire.AgentSpendingCap

/**
 * The agents screens over the session's agent chat. The chat acts on the selected session, so each call that names a
 * session selects it first.
 */
internal class ChatAgentsPort(
    private val chat: AgentChat,
    override val preview: PreviewProxyClient?,
    override val routinesOffered: Boolean,
    override val reachable: Flow<Boolean>,
) : AgentsPort {
    override val chats: StateFlow<AgentChatState> get() = chat.state

    override val resumable: StateFlow<List<AgentResumableSession>?> get() = chat.resumable

    override val browseEvents: Flow<AgentEvent> get() = chat.browseEvents

    override val routines: StateFlow<List<AgentRoutine>?> get() = chat.routines

    override val routineFailure: StateFlow<String?> get() = chat.routineFailure

    override val changes: StateFlow<AgentChangesByChat> get() = chat.changes

    override val github: StateFlow<AgentGitHubByChat> get() = chat.github

    override val peeks: StateFlow<Map<String, TranscriptState>> get() = chat.peeks

    override val caps: StateFlow<Map<String, AgentSpendingCap>> = chat.guard?.caps ?: MutableStateFlow(emptyMap())

    override val dismissedWarnings: StateFlow<Set<String>> = chat.guard?.dismissedWarnings ?: MutableStateFlow(emptySet())

    override fun list() = chat.list()

    override fun start(agentID: String, directory: String?) = chat.start(agentID, directory)

    override fun select(sessionID: String) = chat.select(sessionID)

    override fun close(sessionID: String) {
        chat.select(sessionID)
        chat.close()
    }

    override fun prompt(sessionID: String, text: String) {
        chat.select(sessionID)
        chat.prompt(text)
    }

    override fun rename(sessionID: String, name: String) = chat.rename(sessionID, name)

    override fun approve(sessionID: String, approvalID: String, answer: ApprovalAnswer) {
        chat.select(sessionID)
        chat.approve(approvalID, answer)
    }

    override fun interrupt(sessionID: String) {
        chat.select(sessionID)
        chat.interrupt()
    }

    override fun pause(sessionID: String) = chat.pause(sessionID)

    override fun listResumable() = chat.listResumable()

    override fun resume(session: AgentResumableSession) = chat.resume(session)

    override fun setPermissionMode(sessionID: String, mode: AgentPermissionMode) = chat.setPermissionMode(sessionID, mode)

    override fun setModel(sessionID: String, model: String?) = chat.setModel(sessionID, model)

    override fun browse(path: String?) = chat.browse(path)

    override fun loadChanges(sessionID: String) = chat.loadChanges(sessionID)

    override fun commitChanges(sessionID: String, paths: List<String>, message: String) =
        chat.commitChanges(sessionID, paths, message)

    override fun pushChanges(sessionID: String) = chat.pushChanges(sessionID)

    override fun listRoutines() = chat.listRoutines()

    override fun saveRoutine(routine: AgentRoutine) = chat.saveRoutine(routine)

    override fun deleteRoutine(id: String) = chat.deleteRoutine(id)

    override fun runRoutineNow(id: String) = chat.runRoutineNow(id)

    override fun end(sessionID: String) = chat.end(sessionID)

    override fun closeIfUnused(sessionID: String) = chat.closeIfUnused(sessionID)

    override fun unqueue(sessionID: String, index: Int) = chat.unqueue(sessionID, index)

    override fun releaseHeld(sessionID: String) = chat.releaseHeld(sessionID)

    override fun approvePlan(sessionID: String, approvalID: String, acceptEditsForTurn: Boolean) =
        chat.approvePlan(sessionID, approvalID, acceptEditsForTurn)

    override fun setSpendingCap(sessionID: String, cap: AgentSpendingCap?) {
        chat.guard?.setCap(sessionID, cap)
    }

    override fun dismissWarning(key: String) {
        chat.guard?.dismiss(key)
    }

    override fun peek(cliSessionID: String) = chat.peek(cliSessionID)

    override fun loadGitHub(sessionID: String) = chat.loadGitHub(sessionID)

    override fun performGitHub(sessionID: String, action: AgentGitHubAction) = chat.performGitHub(sessionID, action)
}
