package pl.dmq.peering.session.files

import java.text.Normalizer

/** The folder search: case and accent insensitive, on the trimmed query. */
object FileNameMatch {
    private val marks = Regex("\\p{M}+")

    fun matches(name: String, query: String): Boolean {
        val needle = folded(query.trim())
        return needle.isEmpty() || folded(name).contains(needle)
    }

    private fun folded(text: String): String =
        Normalizer.normalize(text, Normalizer.Form.NFD).replace(marks, "").lowercase()
}
