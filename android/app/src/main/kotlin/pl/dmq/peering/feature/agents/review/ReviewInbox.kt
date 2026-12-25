package pl.dmq.peering.feature.agents.review

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.agent.changes.ReviewChat
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.session.agent.changes.ReviewRejection
import pl.dmq.peering.session.agent.changes.ReviewSendPlan
import pl.dmq.peering.session.agent.changes.ReviewTarget
import pl.dmq.peering.session.agent.changes.ReviewMarkStore
import pl.dmq.peering.session.agent.changes.ReviewMarks
import pl.dmq.peering.session.agent.changes.ReviewQueue
import pl.dmq.peering.session.agent.changes.ReviewRefreshPolicy
import pl.dmq.peering.session.agent.changes.ReviewSource
import pl.dmq.peering.wire.AgentChangedFile
import pl.dmq.peering.wire.AgentSessionState

/**
 * The cross-chat list of changed files that still await a look. It remembers which files were marked reviewed, drops a
 * mark when its file changes again, and asks the computer for each chat's changes when the hub appears or a turn ends.
 */
class ReviewInbox(
    private val port: AgentsPort,
    private val store: ReviewMarkStore,
    scope: CoroutineScope,
    val shelf: ReviewShelf = ReviewShelf(),
    private val nowMillis: () -> Long,
) {
    private val marks = MutableStateFlow(store.load())
    private val policy = ReviewRefreshPolicy()
    private val reachable = MutableStateFlow(true)
    private var lastStates: Map<String, AgentSessionState> = emptyMap()

    init {
        scope.launch { port.chats.collect(::onChatsChanged) }
        scope.launch { port.changes.collect(::absorb) }
        scope.launch {
            port.reachable.collect {
                reachable.value = it
                if (it) onHubAppeared()
            }
        }
    }

    val queue: StateFlow<ReviewQueue> =
        combine(port.chats, port.changes, marks, shelf.filter, reachable, ::build)
            .stateIn(scope, SharingStarted.Eagerly, build(port.chats.value, port.changes.value, marks.value, shelf.filter.value, reachable.value))

    fun setReviewed(chatId: String, file: AgentChangedFile, reviewed: Boolean) = save(marks.value.withReviewed(reviewed, file, chatId))

    /** Marks the selected files reviewed. Only files on screen can be selected, so none is marked unseen. */
    fun setReviewed(selection: Set<ReviewTarget>) = save(
        queue.value.groups.fold(marks.value) { held, group ->
            group.files.filter { ReviewTarget(group.chatId, it.path) in selection }
                .fold(held) { next, entry -> next.withReviewed(true, entry.file, group.chatId) }
        },
    )

    /** The chats still running, each with the comments not yet sent to it. */
    fun chatsWithComments(): List<ReviewChat> = port.chats.value.sessions
        .filter { it.state != AgentSessionState.EXITED }
        .map { ReviewChat(it.id, it.title, shelf.comments(it.id)) }

    fun send(plan: ReviewSendPlan) = plan.items.forEach {
        port.prompt(it.chatId, it.prompt)
        shelf.setComments(it.chatId, emptyList())
    }

    /** Sends each owning chat its prompt and drops the comments it carried. The files stay unreviewed. */
    fun send(rejection: ReviewRejection) = rejection.items.forEach { item ->
        port.prompt(item.chatId, item.prompt)
        shelf.setComments(item.chatId, shelf.comments(item.chatId).filterNot { it.id in item.commentIds })
    }

    fun refresh() = port.chats.value.sessions.filter { it.state != AgentSessionState.EXITED }.forEach { port.loadChanges(it.id) }

    /** The hub came on screen: chats not asked about lately are asked now. */
    fun onHubAppeared() = ask(ReviewRefreshPolicy.Reason.HUB_APPEARED, port.chats.value.sessions.map { it.id })

    /**
     * Asks about chats whose turn just ended, and forgets what belongs to chats that are gone. An empty list is a chat
     * list not received yet, not a reason to forget every mark.
     */
    internal fun onChatsChanged(chats: AgentChatState) {
        val states = chats.sessions.associate { it.id to it.state }
        val finished = states.filter { (id, state) ->
            state == AgentSessionState.IDLE && lastStates[id].let { it == AgentSessionState.WORKING || it == AgentSessionState.AWAITING_APPROVAL }
        }.keys.toList()
        lastStates = states
        if (finished.isNotEmpty()) ask(ReviewRefreshPolicy.Reason.TURN_FINISHED, finished)
        policy.forgetExcept(states.keys)
        if (states.isNotEmpty()) marks.update { it.retaining(states.keys) }
    }

    /** Takes in a chat's answer: a real one outdates marks of files that moved on. */
    internal fun absorb(changes: AgentChangesByChat) {
        var held = marks.value
        for ((chat, state) in changes) state.report?.let { held = held.pruned(chat, it) }
        if (held != marks.value) save(held)
    }

    private fun ask(reason: ReviewRefreshPolicy.Reason, chats: List<String>) {
        if (!reachable.value) return
        policy.chatsToAsk(chats, reason, nowMillis()).forEach(port::loadChanges)
    }

    private fun save(next: ReviewMarks) {
        marks.value = next
        store.save(next)
    }

    private fun build(chats: AgentChatState, changes: AgentChangesByChat, held: ReviewMarks, filter: ReviewFilter, answering: Boolean): ReviewQueue =
        ReviewQueue.of(
            chats.sessions.map { session ->
                val state = changes[session.id]
                ReviewSource(session.id, session.title, session.info.directory, state?.report, state?.loading == true, answering)
            },
            held,
            filter,
        )
}
