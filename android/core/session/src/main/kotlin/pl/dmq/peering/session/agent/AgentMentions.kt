package pl.dmq.peering.session.agent

/** What was sent, read back out of the prompt: the leading `@/path` mentions are the files, the rest is the message. */
object AgentMentions {
    data class Parts(val files: List<String>, val rest: String)

    fun split(text: String): Parts {
        val files = mutableListOf<String>()
        var remaining = text
        while (remaining.startsWith("@/")) {
            val end = remaining.indexOf(' ').takeIf { it >= 0 } ?: remaining.length
            files += remaining.substring(1, end)
            remaining = remaining.substring(end).trimStart(' ')
        }
        return Parts(files, remaining)
    }
}
