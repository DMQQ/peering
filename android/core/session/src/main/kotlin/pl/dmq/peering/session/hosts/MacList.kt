package pl.dmq.peering.session.hosts

/** The Connect screen's one list of computers: paired and nearby together, the readiest first. */
object MacList {
    data class Entry(val hostId: String, val isPaired: Boolean)

    fun ordered(paired: List<String>, nearby: List<String>, active: String?, reachable: Set<String>): List<Entry> {
        val known = paired.toSet()
        val open = paired.filter { it == active }
        val up = paired.filter { it != active && it in reachable }
        val away = paired.filter { it != active && it !in reachable }
        val new = nearby.filterNot { it in known }
        return (open + up).map { Entry(it, isPaired = true) } +
            new.map { Entry(it, isPaired = false) } +
            away.map { Entry(it, isPaired = true) }
    }
}
