package pl.dmq.peering.session.agent

/** A passage quoted at the head of the next message, so it can be answered without copying it by hand. */
object AgentCitation {
    private const val LONGEST = 1_200

    data class Parts(val quote: String?, val body: String)

    fun clipped(passage: String): String {
        val trimmed = passage.trim()
        if (trimmed.length <= LONGEST) return trimmed
        val end = if (trimmed[LONGEST - 1].isHighSurrogate()) LONGEST - 1 else LONGEST
        return trimmed.substring(0, end) + "…"
    }

    fun message(quote: String, reply: String): String {
        val passage = clipped(quote)
        if (passage.isEmpty()) return reply
        val block = passage.split("\n").joinToString("\n") { if (it.isEmpty()) ">" else "> $it" }
        return block + "\n\n" + reply
    }

    /** The block may sit at the head, or at the foot where an earlier version of the app put it. */
    fun split(message: String): Parts {
        val lines = message.split("\n")
        if (isQuoted(lines.first())) {
            val end = lines.indexOfFirst { !isQuoted(it) }.takeIf { it >= 0 } ?: lines.size
            return Parts(dequoted(lines.subList(0, end)), joined(lines.subList(end, lines.size)))
        }
        val trimmed = lines.dropLastWhile { it.isBlank() }
        if (trimmed.isNotEmpty() && isQuoted(trimmed.last())) {
            val start = trimmed.indexOfLast { !isQuoted(it) } + 1
            return Parts(dequoted(trimmed.subList(start, trimmed.size)), joined(trimmed.subList(0, start)))
        }
        return Parts(null, message)
    }

    private fun isQuoted(line: String) = line.startsWith(">")

    private fun dequoted(block: List<String>) = block.joinToString("\n") { it.drop(1).removePrefix(" ") }

    private fun joined(lines: List<String>) = lines.joinToString("\n").trim()
}
