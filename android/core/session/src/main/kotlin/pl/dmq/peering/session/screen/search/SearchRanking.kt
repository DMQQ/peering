package pl.dmq.peering.session.screen.search

import java.text.Normalizer

object SearchRanking {
    private const val RECENT_LIMIT = 8

    /** A file the computer found by rules this ranking does not know ranks after every match it does. */
    private const val UNMATCHED_FILE = 4

    private val MARKS = Regex("\\p{M}+")
    private val BETWEEN_WORDS = Regex("[^\\p{L}\\p{N}]+")

    fun sections(items: List<SearchItem>, query: String, recents: List<String>, limitPerKind: Int = 5): List<SearchSection> {
        val needle = folded(query.trim())
        if (needle.isEmpty()) {
            val byId = items.associateBy { it.id }
            val picked = recents.mapNotNull(byId::get)
            return if (picked.isEmpty()) emptyList() else listOf(SearchSection(null, picked))
        }
        return SearchKind.entries.mapNotNull { kind ->
            val best = items.filter { it.kind == kind }
                .mapNotNull { item -> scoreOf(item, needle)?.let { it to item } }
                .sortedBy { it.first }
                .take(limitPerKind)
                .map { it.second }
            if (best.isEmpty()) null else SearchSection(kind, best)
        }
    }

    fun recording(id: String, recents: List<String>): List<String> = (listOf(id) + recents.filter { it != id }).take(RECENT_LIMIT)

    private fun folded(text: String): String = Normalizer.normalize(text, Normalizer.Form.NFKD).replace(MARKS, "").lowercase()

    /** Lower is better: the start of the title, the start of a word, the initials, then anywhere. */
    private fun scoreOf(item: SearchItem, needle: String): Int? {
        val title = folded(item.title)
        val words = title.split(BETWEEN_WORDS).filter { it.isNotEmpty() }
        return when {
            title.startsWith(needle) -> 0
            words.any { it.startsWith(needle) } -> 1
            words.joinToString("") { it.take(1) }.startsWith(needle) -> 2
            title.contains(needle) -> 3
            item.kind == SearchKind.FILES -> UNMATCHED_FILE
            else -> null
        }
    }
}
