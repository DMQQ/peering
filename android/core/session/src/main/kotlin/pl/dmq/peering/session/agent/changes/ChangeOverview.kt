package pl.dmq.peering.session.agent.changes

import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.wire.AgentChangeKind
import pl.dmq.peering.wire.AgentChangesReport

/** One file the agent edited in the conversation, as the transcript recorded it. */
data class FileEdit(val path: String, val diff: String? = null)

/** A file that changed, from whichever source knew about it. [kind] is null when only the transcript knows of it. */
data class ChangeEntry(
    val path: String,
    val kind: AgentChangeKind?,
    val added: Int,
    val removed: Int,
    val diff: String?,
    val editedByAgent: Boolean,
)

object FileEdits {
    private val editToolNames =
        setOf("Edit", "Write", "NotebookEdit", "MultiEdit", "edit", "write", "patch", "multiedit", "file_change")

    /** Files the agent (and its sub-agents) edited and the CLI did not refuse. */
    fun of(rows: List<TranscriptRow>, directory: String): List<FileEdit> = rows.flatMap { row ->
        when (row) {
            is TranscriptRow.Subagent -> of(row.transcript.rows, directory)
            is TranscriptRow.ToolCall -> listOfNotNull(edit(row, directory))
            else -> emptyList()
        }
    }

    private fun edit(row: TranscriptRow.ToolCall, directory: String): FileEdit? {
        val call = row.call
        val edits = call.name in editToolNames || call.title == "Edit" || call.title == "Write"
        if (!edits || row.status == ToolStatus.Failed || row.status == ToolStatus.Denied) return null
        val path = relativePath(call.filePath ?: return null, directory) ?: return null
        return FileEdit(path, call.diff)
    }

    /** A path inside the folder, relative to it; null for one outside. */
    fun relativePath(path: String, directory: String): String? {
        val relative = path.removePrefix(directory.removeSuffix("/") + "/")
        return relative.takeIf { isInsideFolder(it) }
    }

    private fun isInsideFolder(path: String): Boolean =
        path.isNotEmpty() && !path.startsWith("/") && '\u0000' !in path && path.split('/').none { it == ".." || it.isEmpty() }

    /** Git's answer and the agent's own edits as one list; git's diff wins where there is one. */
    fun entries(report: AgentChangesReport?, edits: List<FileEdit>): List<ChangeEntry> {
        val byPath = LinkedHashMap<String, ChangeEntry>()
        val edited = edits.groupBy { it.path }
        for (file in report?.files.orEmpty()) {
            byPath[file.path] = ChangeEntry(file.path, file.kind, file.added, file.removed, file.diff, file.path in edited)
        }
        for ((path, own) in edited) {
            if (path in byPath) continue
            val diffs = own.mapNotNull { it.diff }
            val lines = diffs.flatMap(ReviewDiff::lines)
            byPath[path] = ChangeEntry(
                path = path,
                kind = null,
                added = lines.count { it.kind == DiffLineKind.ADDED },
                removed = lines.count { it.kind == DiffLineKind.REMOVED },
                diff = diffs.takeIf { it.isNotEmpty() }?.joinToString("\n"),
                editedByAgent = true,
            )
        }
        return byPath.values.sortedWith(compareBy(NaturalOrder) { it.path })
    }
}

/** Everything the Changes screen draws. Only what the filter and the search show is counted, listed or put in the tree. */
data class ChangeOverview(
    val entries: List<ChangeEntry>,
    val tree: ChangeTree,
    /** Changed files the filter took out, before the search narrowed anything. */
    val hiddenCount: Int,
    /** The computer has not answered and the transcript names no edit either, so there is nothing to count yet. */
    val isAwaitingReport: Boolean,
) {
    val added: Int get() = entries.sumOf { it.added }
    val removed: Int get() = entries.sumOf { it.removed }

    companion object {
        fun of(report: AgentChangesReport?, edits: List<FileEdit>, filter: ReviewFilter = ReviewFilter(), search: String = ""): ChangeOverview {
            val all = FileEdits.entries(report, edits)
            val allowed = all.filter { filter.shows(it.path, it.kind, it.editedByAgent) }
            val entries = allowed.filter { ReviewFilter.matches(it.path, search) }
            val changed = all.map { it.path }.toSet()
            val unchanged = report?.paths.orEmpty()
                .filter { it !in changed && filter.showsUnchanged(it) && ReviewFilter.matches(it, search) }
            return ChangeOverview(
                entries,
                ChangeTree(unchanged, entries.map { it.path }.toSet()),
                all.size - allowed.size,
                isAwaitingReport = report == null && all.isEmpty(),
            )
        }
    }
}
