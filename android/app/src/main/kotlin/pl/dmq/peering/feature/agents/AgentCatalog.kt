package pl.dmq.peering.feature.agents

import pl.dmq.peering.feature.terminal.TerminalAgent

/** An agent the Mac can start a chat with. [name] falls back to the id for an agent this build does not know. */
data class AgentOption(val id: String, val name: String)

object AgentCatalog {
    private val names = mapOf(
        "claude" to "Claude Code",
        "codex" to "Codex",
        "opencode" to "OpenCode",
        "gemini" to "Gemini CLI",
        "cursor-agent" to "Cursor",
    )

    fun name(id: String): String = names[id] ?: id

    /** What a new chat or routine can be started with, of the agents the computer declared in its handshake, in its order. */
    fun options(declaredIDs: List<String>): List<AgentOption> =
        declaredIDs.distinct().filterNot { TerminalAgent.byId(it)?.isDiscontinued == true }.map { AgentOption(it, names[it] ?: it) }
}
