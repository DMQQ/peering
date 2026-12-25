package pl.dmq.peering.session.agent.changes

import pl.dmq.peering.wire.AgentChangedFile

/** Which changed files a commit takes. Files the filter hides start out, and stay out until the person shows and ticks them. */
data class CommitSelection(private val unticked: Set<String> = emptySet(), private val tickedHidden: Set<String> = emptySet()) {
    fun isChosen(file: AgentChangedFile, hidden: Boolean = false): Boolean =
        if (hidden) file.path in tickedHidden else file.path !in unticked

    fun toggle(file: AgentChangedFile, hidden: Boolean = false): CommitSelection =
        if (hidden) copy(tickedHidden = tickedHidden.flip(file.path)) else copy(unticked = unticked.flip(file.path))

    /** The files to commit, in the report's order. */
    fun chosen(files: List<AgentChangedFile>, isHidden: (AgentChangedFile) -> Boolean = { false }): List<AgentChangedFile> =
        files.filter { isChosen(it, isHidden(it)) }

    private fun Set<String>.flip(path: String) = if (path in this) this - path else this + path
}
