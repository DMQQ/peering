package pl.dmq.peering.feature.settings

object SettingsSearch {
    /** Every word of [query] must appear in [keywords]. An empty query matches everything. */
    fun matches(keywords: String, query: String): Boolean {
        val words = query.lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }
        val haystack = keywords.lowercase()
        return words.all { it in haystack }
    }
}
