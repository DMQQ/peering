package pl.dmq.peering.session.screen.shortcuts

/** The suggested set without a model: the app's own shortcuts first, then the general ones that suit typing or browsing. */
object ShortcutSuggestions {
    private const val APPLICATION_COUNT = 4
    private const val MAXIMUM_COUNT = 6

    private val typing = listOf("paste", "copy", "undo", "selectall", "find", "save")
    private val browsing = listOf("find", "newtab", "copy", "paste", "close", "undo")

    fun ids(applicationIds: List<String>, isTyping: Boolean): List<String> {
        val general = (if (isTyping) typing else browsing).map { "general.$it" }
        return (applicationIds.take(APPLICATION_COUNT) + general).distinct().take(MAXIMUM_COUNT)
    }

    /** The suggested keys first, then the rest of [others] that are not the same keystroke. */
    fun <T> ordered(suggested: List<T>, others: List<T>, keystroke: (T) -> Any): List<T> {
        val taken = suggested.map(keystroke).toSet()
        return suggested + others.filterNot { keystroke(it) in taken }
    }
}
