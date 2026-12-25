package pl.dmq.peering.widget

data class KnownComputer(
    val id: String,
    val name: String,
    val lastConnectedAtMillis: Long? = null,
    val reported: MacReported? = null,
    val reportedAtMillis: Long? = null,
)

enum class ComputerPresence { CONNECTED, ONLINE, OFFLINE }

/** The paired computers as the widgets draw them: the one the session is on, the ones open, and the ones the relay reports up. */
data class QuickConnectSnapshot(
    val computers: List<KnownComputer> = emptyList(),
    val connectedId: String? = null,
    val onlineIds: Set<String> = emptySet(),
    val openIds: Set<String> = emptySet(),
) {
    fun status(computer: KnownComputer): MacWidgetStatus = MacWidgetStatus.of(computer, openIds, connectedId)

    fun presence(id: String): ComputerPresence = when {
        id == connectedId -> ComputerPresence.CONNECTED
        id in onlineIds -> ComputerPresence.ONLINE
        else -> ComputerPresence.OFFLINE
    }

    /** The name the small tile shows: the connected computer, else the first one. */
    val headline: KnownComputer? get() = computers.firstOrNull { it.id == connectedId } ?: computers.firstOrNull()
}

/** In the order a list shows first: the chat waiting on the person, then the busy ones. */
enum class AgentChatTone(val rank: Int) {
    NEEDS_YOU(0),
    WORKING(1),
    FAILED(2),
    FINISHED(3),
}

data class AgentChatEntry(
    val id: String,
    val hostId: String?,
    val title: String,
    val folder: String,
    val tone: AgentChatTone,
    val updatedAtSeconds: Long,
    /** What the chat is doing or, for one waiting on an answer, what it asks to run: the command or file, as one short line. */
    val activity: String? = null,
    /** How far through its own plan the chat is; [planTotal] is 0 when it has none. */
    val planDone: Int = 0,
    val planTotal: Int = 0,
    val planStepNumber: Int? = null,
    val planStep: String? = null,
    val agentId: String = "",
) {
    val hasUnfinishedPlan: Boolean get() = planTotal > 0 && planDone < planTotal
}

/** The chats the widget lists, with the time the app last wrote them. */
data class AgentsSnapshot(
    val chats: List<AgentChatEntry> = emptyList(),
    val publishedAtSeconds: Long = 0,
) {
    val waiting: Int get() = chats.count { it.tone == AgentChatTone.NEEDS_YOU }
    val working: Int get() = chats.count { it.tone == AgentChatTone.WORKING }

    /** The chats asking for an answer, which the Waiting on you widget lists. */
    val needingYou: List<AgentChatEntry> get() = chats.filter { it.tone == AgentChatTone.NEEDS_YOU }

    /** A list the app stopped refreshing (it was closed) reads as old, not live. */
    fun isStale(nowSeconds: Long): Boolean = chats.isNotEmpty() && nowSeconds - publishedAtSeconds > STALE_AFTER_SECONDS

    companion object {
        const val STALE_AFTER_SECONDS = 600L
    }
}

/** How a routine's last run went, in the terms the Routines widget draws. */
enum class RoutineTone { NEVER_RUN, RUNNING, SUCCEEDED, FAILED, STOPPED, SKIPPED }

/** [nextRunAtMillis] is Unix time in milliseconds, or null when the Mac has not scheduled one. */
data class RoutineEntry(
    val id: String,
    val name: String,
    val tone: RoutineTone,
    val nextRunAtMillis: Long?,
    val isEnabled: Boolean,
)

/** The routines of the computer the phone last looked at, running ones first. */
data class RoutinesSnapshot(val routines: List<RoutineEntry> = emptyList())
