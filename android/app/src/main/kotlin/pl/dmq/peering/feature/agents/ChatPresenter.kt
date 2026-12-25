package pl.dmq.peering.feature.agents

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.agent.AgentChatPhase
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.AgentExpiry
import pl.dmq.peering.session.agent.AgentModelName
import pl.dmq.peering.session.agent.AgentRecap
import pl.dmq.peering.session.agent.isPaused
import pl.dmq.peering.wire.AgentPermissionMode
import pl.dmq.peering.wire.AgentSessionState

/** What stands under the conversation: the text box, or the way to go on with a chat that cannot take a message. */
enum class ChatBottom {
    COMPOSER,
    PAUSED,
    EXPIRED,
}

/** What the chat screen's top bar, body and bottom need from the selected chat. */
data class ChatUi(
    val sessionID: String?,
    val title: String,
    val directory: String,
    val agentName: String,
    val agentID: String,
    val chip: ContextChip?,
    val usage: UsageUi,
    val ended: Boolean,
    val phase: AgentChatPhase,
    val bottom: ChatBottom,
    val model: String?,
    val offersModel: Boolean,
    val modelChoices: List<String>,
    val permissionModes: List<AgentPermissionMode>,
    /** Null when there is only one way to act, so there is nothing to lead the header with. */
    val mode: AgentPermissionMode?,
    /** Chats with a card in the grid: the open ones, and always this one. */
    val openChats: Int,
    val otherChatWaits: Boolean,
)

/** The selected chat as its screen frames it. */
class ChatPresenter(
    private val port: AgentsPort,
    private val scope: CoroutineScope,
) {
    private val resumed = MutableStateFlow<Set<String>>(emptySet())
    private val gaveUp = MutableStateFlow<Set<String>>(emptySet())

    val ui: StateFlow<ChatUi> = combine(port.chats, resumed, gaveUp, ::derive)
        .stateIn(scope, SharingStarted.Eagerly, derive(port.chats.value, emptySet(), emptySet()))

    init {
        scope.launch {
            port.chats.map { chats -> chats.selected?.takeUnless { it.historyLoaded }?.id }.distinctUntilChanged().collectLatest { id ->
                if (id == null) return@collectLatest
                delay(AgentChatPhase.GIVE_UP_MILLIS)
                gaveUp.update { it + id }
            }
        }
    }

    /** A stopped chat opens to read; nothing on the computer starts until this is asked for. */
    fun continueChat() {
        ui.value.sessionID?.let { id -> resumed.update { it + id } }
    }

    /** A new chat in the same folder; returns its opening message, a recap of this one, to seed the box with. */
    fun continueInNewChat(): String? {
        val session = port.chats.value.selected ?: return null
        port.start(session.info.agentID, session.info.directory)
        return AgentRecap.text(session.transcript.rows)
    }

    /** Ends the chat and moves to another. True when none is left, so the screen should be left. */
    fun end(): Boolean {
        val sessionID = ui.value.sessionID ?: return false
        val next = port.chats.value.sessions.firstOrNull { it.id != sessionID }?.id
        port.end(sessionID)
        next?.let(port::select)
        return next == null
    }

    /** A chat left before anything was said is closed. */
    fun leave(sessionID: String) {
        port.closeIfUnused(sessionID)
    }

    fun rename(name: String) {
        ui.value.sessionID?.let { port.rename(it, name) }
    }

    fun suggest(text: String) {
        val sessionID = ui.value.sessionID ?: return
        port.prompt(sessionID, text)
    }

    private fun derive(chats: AgentChatState, resumedIDs: Set<String>, gaveUpIDs: Set<String>): ChatUi {
        val session = chats.selected
        val usage = session?.info?.usage
        val state = session?.state
        val agentID = session?.info?.agentID.orEmpty()
        val modes = session?.info?.permissionModes.orEmpty()
        return ChatUi(
            sessionID = session?.id,
            title = session?.title.orEmpty(),
            directory = session?.info?.directory.orEmpty(),
            agentName = session?.let { AgentCatalog.name(it.info.agentID) }.orEmpty(),
            agentID = agentID,
            chip = ContextChip.of(usage),
            usage = UsageUi.of(usage),
            ended = state == AgentSessionState.EXITED || state == AgentSessionState.FAILED,
            phase = phase(session, gaveUpIDs),
            bottom = bottom(session, resumedIDs),
            model = session?.info?.model,
            offersModel = AgentModelName.offersPicker(agentID),
            modelChoices = AgentModelName.suggestions(agentID, session?.info?.modelChoices.orEmpty()),
            permissionModes = modes,
            mode = if (modes.size > 1) session?.info?.permissionMode ?: modes.first() else null,
            openChats = chats.sessions.count { it.id == session?.id || !it.isPaused },
            otherChatWaits = chats.sessions.any { it.id != session?.id && it.state == AgentSessionState.AWAITING_APPROVAL },
        )
    }

    private fun phase(session: AgentChatSession?, gaveUpIDs: Set<String>): AgentChatPhase {
        if (session == null) return AgentChatPhase.LOADING
        val empty = session.transcript.rows.isEmpty() && session.queue.isEmpty()
        return AgentChatPhase.of(empty, session.historyLoaded, session.id in gaveUpIDs)
    }

    private fun bottom(session: AgentChatSession?, resumedIDs: Set<String>): ChatBottom = when {
        session == null -> ChatBottom.COMPOSER
        session.isPaused && session.id !in resumedIDs -> ChatBottom.PAUSED
        AgentExpiry.isExpired(session.transcript.rows) -> ChatBottom.EXPIRED
        else -> ChatBottom.COMPOSER
    }
}
