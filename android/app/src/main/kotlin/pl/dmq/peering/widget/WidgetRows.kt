package pl.dmq.peering.widget

/** What a list widget draws at a given height, decided apart from Glance so it can be tested. */
internal object WidgetRows {
    /** Rows that fit, each with its activity line from 220 dp up: two rows compact, three, then four on a large widget. */
    fun count(heightDp: Int): Int = when {
        heightDp >= LARGE_DP -> 4
        heightDp >= ACTIVITY_DP -> 3
        else -> 2
    }

    /** The compact two-row widget leaves no room for what a chat asks to run. */
    fun showsActivity(heightDp: Int): Boolean = heightDp >= ACTIVITY_DP

    /** The chats left over, as a plain number so it needs no translation; null when none are. */
    fun extra(total: Int, shown: Int): String? = (total - shown).takeIf { it > 0 }?.let { "+$it" }

    /** Where a chat runs: the computer's name when the phone knows several, then the folder. */
    fun location(computerName: String?, folder: String): String =
        listOfNotNull(computerName?.takeIf { it.isNotEmpty() }, folder.takeIf { it.isNotEmpty() }).joinToString(" · ")

    /** The computer a chat runs on, by name, only when there is a choice of computers. */
    fun computerName(chat: AgentChatEntry, computers: List<KnownComputer>): String? {
        if (computers.size < 2) return null
        return computers.firstOrNull { it.id == chat.hostId }?.name?.takeIf { it.isNotEmpty() }
    }

    /** One filled segment per finished step and one empty per step still to do, capped so a long plan stays legible. */
    fun segments(done: Int, total: Int): List<Boolean> {
        if (total <= 0) return emptyList()
        val shown = minOf(total, MAX_SEGMENTS)
        val filled = (done.coerceIn(0, total).toLong() * shown / total).toInt()
        return List(shown) { it < filled }
    }

    /** What a chat is doing, as its row's second line, or null to fall back to the words for its state. A stale list says nothing it cannot vouch for. */
    fun activityLine(chat: AgentChatEntry, stale: Boolean): String? {
        if (stale || chat.tone != AgentChatTone.NEEDS_YOU && chat.tone != AgentChatTone.WORKING) return null
        return chat.activity?.takeIf { it.isNotBlank() }
    }

    private const val ACTIVITY_DP = 220
    private const val LARGE_DP = 280
    private const val MAX_SEGMENTS = 8
}

/** What the Computer status widget says: the computer, how it stands, what its chats are doing, and the action. */
internal data class MacStatusModel(
    val name: String?,
    val presence: ComputerPresence?,
    val waitingChats: Int,
    val workingChats: Int,
) {
    /** Open the session when one is up, else start one. */
    val opensSession: Boolean get() = presence == ComputerPresence.CONNECTED

    companion object {
        fun of(quick: QuickConnectSnapshot, agents: AgentsSnapshot): MacStatusModel {
            val headline = quick.headline
            val own = agents.chats.filter { headline != null && it.hostId == headline.id }
            return MacStatusModel(
                name = headline?.name?.takeIf { it.isNotEmpty() },
                presence = headline?.let { quick.presence(it.id) },
                waitingChats = own.count { it.tone == AgentChatTone.NEEDS_YOU },
                workingChats = own.count { it.tone == AgentChatTone.WORKING },
            )
        }
    }
}
