package pl.dmq.peering.session.notices

/** One SSH shell that has not ended. */
data class TerminalCardShell(val id: String, val serverName: String, val isLive: Boolean)

/** What the notification for open SSH shells says. [startedAtMillis] is null while nothing is connected yet. */
data class TerminalCard(val serverName: String, val startedAtMillis: Long?, val shellCount: Int)

/** Named after the newest shell and timed from the oldest connected one, as the iOS card is. */
class TerminalCardTracker(private val nowMillis: () -> Long) {
    private val started = HashMap<String, Long>()

    fun next(shells: List<TerminalCardShell>): TerminalCard? {
        started.keys.retainAll(shells.map { it.id }.toSet())
        shells.filter { it.isLive }.forEach { started.getOrPut(it.id, nowMillis) }
        val newest = shells.lastOrNull() ?: return null
        val since = shells.filter { it.isLive }.mapNotNull { started[it.id] }.minOrNull()
        return TerminalCard(newest.serverName, since, shells.size)
    }
}
