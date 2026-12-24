package pl.dmq.peering.session.agent

/** How a chat's model is named and which ones are offered. */
object AgentModelName {
    private val claudeModels = listOf("claude-fable-5-1", "claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-4-5")
    private val dated = Regex("-\\d{8}$")
    private val version = Regex("(\\d)-(\\d{1,2})(?=-|$)")

    /** `claude-opus-4-1-20250805` reads as `opus-4.1`. */
    fun short(name: String): String = name.removePrefix("claude-").replace(dated, "").replace(version, "$1.$2")

    /** The CLI answers an alias with a dated full name, so a choice is current when the name contains it. */
    fun isCurrent(choice: String, current: String?): Boolean = current?.contains(choice) == true

    /** Claude's are exact ids, so a chat says which version it runs on; Codex's come from the computer. */
    fun suggestions(agentID: String, hostChoices: List<String>): List<String> =
        if (agentID == "claude") claudeModels else hostChoices

    fun offersPicker(agentID: String): Boolean = agentID == "claude" || agentID == "codex"
}
