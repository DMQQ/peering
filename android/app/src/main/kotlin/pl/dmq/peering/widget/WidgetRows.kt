package pl.dmq.peering.widget

/** What a list widget draws at a given height, decided apart from Glance so it can be tested. */
internal object WidgetRows {
    /** Two rows on a medium widget, four on a large one. */
    fun count(heightDp: Int): Int = if (heightDp >= LARGE_DP) 4 else 2

    /** A medium widget leaves no room for what a chat asks to run. */
    fun showsActivity(heightDp: Int): Boolean = heightDp >= LARGE_DP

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

    /** What a chat is doing, as its row's second line, or null to fall back to the words for its state. A stale list says nothing it cannot vouch for. */
    fun activityLine(chat: AgentChatEntry, stale: Boolean): String? {
        if (stale || chat.tone != AgentChatTone.NEEDS_YOU && chat.tone != AgentChatTone.WORKING) return null
        return chat.activity?.takeIf { it.isNotBlank() }
    }

    private const val LARGE_DP = 250
}

/** What the Mac status widget says: whether a session is up, and to which Mac, or else the one used last. */
internal data class MacStatusText(val isConnected: Boolean, val name: String?, val others: Int) {
    companion object {
        fun of(quick: QuickConnectSnapshot): MacStatusText {
            val open = quick.computers.filter { it.id in quick.openIds }
            val shown = open.firstOrNull() ?: quick.computers.firstOrNull()
            return MacStatusText(open.isNotEmpty(), shown?.name, (open.size - 1).coerceAtLeast(0))
        }
    }
}

/** The routine the widget leads with: the one running now, else the enabled one due soonest, else the first. */
internal object RoutineLead {
    fun of(routines: List<RoutineEntry>): RoutineEntry? =
        routines.firstOrNull { it.tone == RoutineTone.RUNNING }
            ?: routines.filter { it.isEnabled && it.nextRunAtMillis != null }.minByOrNull { it.nextRunAtMillis ?: Long.MAX_VALUE }
            ?: routines.firstOrNull()
}
