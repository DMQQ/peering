package pl.dmq.peering.session.agent

/** The order a person has put their open chats in, applied over whatever order the Mac lists them in. */
object AgentTabOrder {
    /** [ids] in the [remembered] order. Ones the memory has never seen keep their own order and follow the rest, so a new chat lands at the end. */
    fun applied(remembered: List<String>, ids: List<String>): List<String> {
        val present = ids.toSet()
        val known = remembered.filter { it in present }
        val knownSet = known.toSet()
        return known + ids.filter { it !in knownSet }
    }

    /** [moved] placed where [target] is: before it when dragged backwards, after it when dragged forwards, as a dropped card takes the place it lands on. */
    fun moving(moved: String, target: String, ids: List<String>): List<String> {
        val from = ids.indexOf(moved)
        val to = ids.indexOf(target)
        if (moved == target || from < 0 || to < 0) return ids
        return ids.toMutableList().apply {
            removeAt(from)
            add(to, moved)
        }
    }
}
