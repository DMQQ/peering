package pl.dmq.peering.session.screen.dock

import java.text.Collator
import java.text.Normalizer

/** The computer's apps as the dock's picker lists them: each once, by name, narrowed by [of]'s query. */
object DockAppChoices {
    private val marks = Regex("\\p{Mn}+")

    fun of(apps: List<DockLayout.PinnedApp>, query: String): List<DockLayout.PinnedApp> {
        val wanted = fold(query)
        val collator = Collator.getInstance()
        return apps.distinctBy { it.bundleIdentifier }
            .filter { wanted in fold(it.title) }
            .sortedWith { one, other -> collator.compare(one.title, other.title) }
    }

    private fun fold(text: String): String = Normalizer.normalize(text, Normalizer.Form.NFD).replace(marks, "").lowercase()
}
