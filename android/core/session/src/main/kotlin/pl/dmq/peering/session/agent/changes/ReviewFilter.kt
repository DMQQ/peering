package pl.dmq.peering.session.agent.changes

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.AgentChangeKind
import pl.dmq.peering.wire.AgentChangedFile

/** Which changed files the review lists count and show. A hidden file is not pending. */
@Serializable
data class ReviewFilter(
    /** Any path component starting with a dot. */
    val hidesHiddenFolders: Boolean = true,
    val showsUntracked: Boolean = true,
    val kinds: Set<AgentChangeKind> = AgentChangeKind.entries.toSet(),
    /** Only the Changes screen can apply it: it needs the chat's transcript, which To review does not read. */
    val onlyAgentEdited: Boolean = false,
    /** Paths containing any of these (ignoring case) are hidden. */
    val hiddenPatterns: List<String> = emptyList(),
) {
    val isDefault: Boolean get() = this == ReviewFilter()

    /** At rest for a screen that cannot apply the agent-edited rule. */
    val isDefaultIgnoringAgentRule: Boolean get() = copy(onlyAgentEdited = false).isDefault

    /** To review's rule: the agent-edited setting does not apply there. */
    fun shows(file: AgentChangedFile): Boolean = shows(file.path, file.kind)

    /** A file only the transcript knows of has no kind, so the kind rules leave it alone. */
    fun shows(path: String, kind: AgentChangeKind?, editedByAgent: Boolean): Boolean =
        shows(path, kind) && (!onlyAgentEdited || editedByAgent)

    /** An untouched file in the project tree: the path rules apply, and no such file meets the agent rule. */
    fun showsUnchanged(path: String): Boolean = !onlyAgentEdited && shows(path, null)

    private fun shows(path: String, kind: AgentChangeKind?): Boolean {
        if (kind != null && (kind !in kinds || kind == AgentChangeKind.UNTRACKED && !showsUntracked)) return false
        if (hidesHiddenFolders && hasHiddenComponent(path)) return false
        return hiddenPatterns.none { path.contains(it, ignoreCase = true) }
    }

    fun addingPattern(pattern: String): ReviewFilter {
        val trimmed = pattern.trim()
        if (trimmed.isEmpty() || hiddenPatterns.any { it.equals(trimmed, ignoreCase = true) }) return this
        return copy(hiddenPatterns = hiddenPatterns + trimmed)
    }

    fun removingPattern(pattern: String): ReviewFilter = copy(hiddenPatterns = hiddenPatterns - pattern)

    fun toggling(kind: AgentChangeKind): ReviewFilter = copy(kinds = if (kind in kinds) kinds - kind else kinds + kind)

    private fun hasHiddenComponent(path: String): Boolean =
        path.split('/').any { it.startsWith(".") && it != "." && it != ".." }

    companion object {
        /** The search box narrows a list without changing what counts as pending. */
        fun matches(path: String, search: String): Boolean = search.trim().let { it.isEmpty() || path.contains(it, ignoreCase = true) }
    }
}

/** The filter as one value in the phone's store. A value that cannot be read is the default. */
class ReviewFilterStore(private val store: KeyValueStore, private val key: String = "agent_review_filter") {
    private val json = Json { ignoreUnknownKeys = true }

    fun load(): ReviewFilter =
        store.read(key)?.let { raw -> runCatching { json.decodeFromString<ReviewFilter>(raw) }.getOrNull() } ?: ReviewFilter()

    fun save(filter: ReviewFilter) = store.write(key, json.encodeToString(ReviewFilter.serializer(), filter))
}
