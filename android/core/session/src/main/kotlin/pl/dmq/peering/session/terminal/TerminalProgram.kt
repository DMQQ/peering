package pl.dmq.peering.session.terminal

/**
 * A full-screen program lays out for eighty columns, and only the smallest type size holds them on an upright phone, so
 * the size is set when one is asked for. Programs started from the computer's keyboard are not this end's business.
 */
object TerminalProgram {
    private val fullScreen = setOf(
        "claude", "codex", "opencode", "hermes", "gemini", "vim", "vi", "nvim", "view", "top", "htop", "btop", "less",
        "more", "man", "tmux", "screen", "emacs", "nano", "pico", "w3m", "lynx", "irssi", "weechat",
    )
    private val wrappers = setOf("sudo", "doas", "env", "command", "nohup", "time")

    /** Only the first non-wrapper word is looked at: `grep vim` is not vim. */
    fun prefersSmallText(command: String): Boolean {
        val program = command.split(' ', '\t')
            .filter { it.isNotEmpty() && '=' !in it }
            .map { it.lowercase().trimEnd('/').substringAfterLast('/') }
            .firstOrNull { it !in wrappers }
        return program in fullScreen
    }
}
