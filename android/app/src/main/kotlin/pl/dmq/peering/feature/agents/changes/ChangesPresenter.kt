package pl.dmq.peering.feature.agents.changes

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.feature.agents.review.ReviewShelf
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.changes.AgentChangesByChat
import pl.dmq.peering.session.agent.changes.ChangeEntry
import pl.dmq.peering.session.agent.changes.ChangeOverview
import pl.dmq.peering.session.agent.changes.ChangeTree
import pl.dmq.peering.session.agent.changes.DiffLine
import pl.dmq.peering.session.agent.changes.DiffLineKind
import pl.dmq.peering.session.agent.changes.FileEdit
import pl.dmq.peering.session.agent.changes.FileEdits
import pl.dmq.peering.session.agent.changes.ReviewComment
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.session.agent.changes.ReviewPrompt
import pl.dmq.peering.session.agent.changes.ReviewPromptWords
import pl.dmq.peering.wire.AgentChangeKind

data class ChangeEntryUi(
    val path: String,
    val name: String,
    val folder: String,
    /** Null where only the transcript knows of the change. */
    val kind: AgentChangeKind?,
    val added: Int,
    val removed: Int,
    val diff: String?,
    val commentCount: Int,
    val editedByAgent: Boolean = false,
)

data class ChangesUi(
    val entries: List<ChangeEntryUi> = emptyList(),
    val added: Int = 0,
    val removed: Int = 0,
    /** No answer from the computer yet. */
    val waiting: Boolean = true,
    val message: String? = null,
    val truncated: Boolean = false,
    val canCommit: Boolean = false,
    val comments: List<ReviewComment> = emptyList(),
    val hidden: Int = 0,
    val search: String = "",
    val showsAllFiles: Boolean = false,
    val treeRows: List<ChangeTree.Row> = emptyList(),
    val filter: ReviewFilter = ReviewFilter(),
)

/** What the reader did to the view of the list, as opposed to what the computer said. */
private data class ListView(val search: String = "", val showsAllFiles: Boolean = false, val toggled: Set<String> = emptySet())

/** The files of one chat that the agent edited, from its conversation. */
internal fun agentEdits(chats: AgentChatState, sessionID: String): List<FileEdit> =
    chats.session(sessionID)?.let { FileEdits.of(it.transcript.rows, it.info.directory) }.orEmpty()

/** One chat's Changes screen: the files that changed, and the comments the reader has written so far. */
class ChangesPresenter(
    private val port: AgentsPort,
    private val sessionID: String,
    scope: CoroutineScope,
    private val shelf: ReviewShelf = ReviewShelf(),
) {
    private val view = MutableStateFlow(ListView())

    val ui: StateFlow<ChangesUi> = combine(port.changes, port.chats, shelf.comments, shelf.filter, view) { changes, chats, written, filter, shown ->
        derive(changes, chats, written[sessionID].orEmpty(), filter, shown)
    }.stateIn(
        scope,
        SharingStarted.Eagerly,
        derive(port.changes.value, port.chats.value, shelf.comments(sessionID), shelf.filter.value, view.value),
    )

    fun refresh() = port.loadChanges(sessionID)

    /** The file as the computer and the transcript know it, whether or not the list shows it. */
    fun entry(path: String): ChangeEntryUi? = ui.value.entries.firstOrNull { it.path == path }
        ?: FileEdits.entries(port.changes.value[sessionID]?.report, agentEdits(port.chats.value, sessionID))
            .firstOrNull { it.path == path }?.let { row(it, ui.value.comments) }

    fun commentsOn(path: String): List<ReviewComment> = ui.value.comments.filter { it.path == path }

    fun search(text: String) = view.update { it.copy(search = text) }

    fun showAllFiles(all: Boolean) = view.update { it.copy(showsAllFiles = all) }

    /** Folders with a change start open and the rest closed; a tap flips whichever it was. */
    fun toggleFolder(path: String) = view.update { it.copy(toggled = if (path in it.toggled) it.toggled - path else it.toggled + path) }

    fun setFilter(filter: ReviewFilter) = shelf.setFilter(filter)

    /** A remark on [line] of [path], or on the whole file when [line] is null. Blank text is dropped. */
    fun addComment(path: String, text: String, line: DiffLine? = null) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val comment = ReviewComment(
            id = shelf.nextCommentId(),
            path = path,
            text = trimmed,
            line = line?.commentNumber,
            onRemovedLine = line?.kind == DiffLineKind.REMOVED,
            quote = line?.text,
        )
        shelf.setComments(sessionID, shelf.comments(sessionID) + comment)
    }

    fun removeComment(id: Long) = shelf.setComments(sessionID, shelf.comments(sessionID).filterNot { it.id == id })

    /** Sends every comment to the agent as one prompt and clears them; false when there was nothing to send. */
    fun sendReview(words: ReviewPromptWords): Boolean {
        val written = shelf.comments(sessionID)
        if (written.isEmpty()) return false
        port.prompt(sessionID, ReviewPrompt.text(written, words))
        shelf.setComments(sessionID, emptyList())
        return true
    }

    private fun row(entry: ChangeEntry, written: List<ReviewComment>) = ChangeEntryUi(
        path = entry.path,
        name = entry.path.substringAfterLast('/'),
        folder = entry.path.substringBeforeLast('/', ""),
        kind = entry.kind,
        added = entry.added,
        removed = entry.removed,
        diff = entry.diff,
        commentCount = written.count { it.path == entry.path },
        editedByAgent = entry.editedByAgent,
    )

    private fun derive(
        changes: AgentChangesByChat,
        chats: AgentChatState,
        written: List<ReviewComment>,
        filter: ReviewFilter,
        shown: ListView,
    ): ChangesUi {
        val report = changes[sessionID]?.report
        val overview = ChangeOverview.of(report, agentEdits(chats, sessionID), filter, shown.search)
        val tree = overview.tree
        val expanded = if (shown.search.isNotEmpty()) {
            tree.allFolders
        } else {
            val open = tree.foldersWithChanges
            (open - shown.toggled) + (shown.toggled - open)
        }
        return ChangesUi(
            entries = overview.entries.map { row(it, written) },
            added = overview.added,
            removed = overview.removed,
            waiting = report == null && overview.entries.isEmpty() && overview.hiddenCount == 0,
            message = report?.message,
            truncated = report?.truncated == true,
            canCommit = report?.isRepository == true,
            comments = written,
            hidden = overview.hiddenCount,
            search = shown.search,
            showsAllFiles = shown.showsAllFiles,
            treeRows = tree.rows(expanded),
            filter = filter,
        )
    }
}
