package pl.dmq.peering.feature.terminal

/** A command line agent a shell can start. [command] is what the computer reports as installed and what is typed. */
data class TerminalAgent(
    val id: String,
    val name: String,
    val command: String,
    /** No longer offered, and kept here for the name of its old chats and launches. */
    val isDiscontinued: Boolean = false,
) {
    companion object {
        private val all = listOf(
            TerminalAgent("claude", "Claude Code", "claude"),
            TerminalAgent("codex", "Codex", "codex"),
            TerminalAgent("opencode", "OpenCode", "opencode"),
            TerminalAgent("hermes", "Hermes", "hermes"),
            TerminalAgent("gemini", "Gemini CLI", "gemini", isDiscontinued = true),
            TerminalAgent("cursor-agent", "Cursor", "cursor-agent"),
            TerminalAgent("aider", "Aider", "aider"),
        )

        /** What a new terminal can be started with. */
        val offered: List<TerminalAgent> = all.filterNot { it.isDiscontinued }

        fun byId(id: String): TerminalAgent? = all.firstOrNull { it.id == id }
    }
}
