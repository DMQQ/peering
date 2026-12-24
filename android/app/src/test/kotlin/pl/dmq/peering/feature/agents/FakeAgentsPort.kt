package pl.dmq.peering.feature.agents

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.emptyFlow
import pl.dmq.peering.session.agent.ApprovalAnswer
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.session.agent.github.AgentGitHubByChat
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentPermissionMode
import pl.dmq.peering.wire.AgentResumableSession
import pl.dmq.peering.wire.AgentRoutine
import pl.dmq.peering.wire.AgentSpendingCap

class FakeAgentsPort(
    initial: AgentChatState = AgentChatState(),
) : AgentsPort {
    val chatState = MutableStateFlow(initial)
    val resumableList = MutableStateFlow<List<AgentResumableSession>?>(null)
    val calls = mutableListOf<String>()

    val changesState = MutableStateFlow<AgentChangesByChat>(emptyMap())

    val routineList = MutableStateFlow<List<AgentRoutine>?>(null)
    val routineProblem = MutableStateFlow<String?>(null)
    val saved = mutableListOf<AgentRoutine>()

    override val routines: StateFlow<List<AgentRoutine>?> get() = routineList

    override val routineFailure: StateFlow<String?> get() = routineProblem

    override val routinesOffered: Boolean = true

    override val preview: PreviewProxyClient? = null

    override val changes: StateFlow<AgentChangesByChat> get() = changesState

    override val chats: StateFlow<AgentChatState> get() = chatState

    override val resumable: StateFlow<List<AgentResumableSession>?> get() = resumableList

    override val browseEvents: Flow<AgentEvent> get() = emptyFlow()

    override fun list() {
        calls += "list"
    }

    override fun start(agentID: String, directory: String?) {
        calls += "start:$agentID:$directory"
    }

    override fun select(sessionID: String) {
        calls += "select:$sessionID"
    }

    override fun close(sessionID: String) {
        calls += "close:$sessionID"
    }

    override fun prompt(sessionID: String, text: String) {
        calls += "prompt:$sessionID:$text"
    }

    override fun rename(sessionID: String, name: String) {
        calls += "rename:$sessionID:$name"
    }

    override fun approve(sessionID: String, approvalID: String, answer: ApprovalAnswer) {
        calls += "approve:$sessionID:$approvalID:$answer"
    }

    override fun interrupt(sessionID: String) {
        calls += "interrupt:$sessionID"
    }

    override fun setPermissionMode(sessionID: String, mode: AgentPermissionMode) {
        calls += "mode:$sessionID:$mode"
    }

    override fun setModel(sessionID: String, model: String?) {
        calls += "model:$sessionID:$model"
    }

    override fun browse(path: String?) {
        calls += "browse:$path"
    }

    override fun pause(sessionID: String) {
        calls += "pause:$sessionID"
    }

    override fun listResumable() {
        calls += "listResumable"
    }

    override fun resume(session: AgentResumableSession) {
        calls += "resume:${session.agentID}:${session.cliSessionID}"
    }

    override fun loadChanges(sessionID: String) {
        calls += "changes:$sessionID"
    }

    override fun commitChanges(sessionID: String, paths: List<String>, message: String) {
        calls += "commit:$sessionID:${paths.joinToString(",")}:$message"
    }

    override fun listRoutines() {
        calls += "listRoutines"
    }

    override fun saveRoutine(routine: AgentRoutine) {
        saved += routine
        calls += "saveRoutine:${routine.id}"
    }

    override fun deleteRoutine(id: String) {
        calls += "deleteRoutine:$id"
    }

    override fun runRoutineNow(id: String) {
        calls += "runRoutineNow:$id"
    }

    override fun pushChanges(sessionID: String) {
        calls += "push:$sessionID"
    }

    val githubState = MutableStateFlow<AgentGitHubByChat>(emptyMap())
    val peeked = MutableStateFlow<Map<String, TranscriptState>>(emptyMap())
    val capped = MutableStateFlow<Map<String, AgentSpendingCap>>(emptyMap())
    val dismissed = MutableStateFlow<Set<String>>(emptySet())

    override val github: StateFlow<AgentGitHubByChat> get() = githubState

    override val peeks: StateFlow<Map<String, TranscriptState>> get() = peeked

    override val caps: StateFlow<Map<String, AgentSpendingCap>> get() = capped

    override val dismissedWarnings: StateFlow<Set<String>> get() = dismissed

    override fun end(sessionID: String) {
        calls += "end:$sessionID"
    }

    override fun closeIfUnused(sessionID: String) {
        calls += "closeIfUnused:$sessionID"
    }

    override fun unqueue(sessionID: String, index: Int) {
        calls += "unqueue:$sessionID:$index"
    }

    override fun releaseHeld(sessionID: String) {
        calls += "releaseHeld:$sessionID"
    }

    override fun approvePlan(sessionID: String, approvalID: String, acceptEditsForTurn: Boolean) {
        calls += "approvePlan:$sessionID:$approvalID:$acceptEditsForTurn"
    }

    override fun setSpendingCap(sessionID: String, cap: AgentSpendingCap?) {
        calls += "cap:$sessionID:${cap?.costUSD}:${cap?.contextPercent}"
    }

    override fun dismissWarning(key: String) {
        calls += "dismissWarning:$key"
    }

    override fun peek(cliSessionID: String) {
        calls += "peek:$cliSessionID"
    }

    override fun loadGitHub(sessionID: String) {
        calls += "github:$sessionID"
    }

    override fun performGitHub(sessionID: String, action: AgentGitHubAction) {
        calls += "githubAction:$sessionID:$action"
    }
}
