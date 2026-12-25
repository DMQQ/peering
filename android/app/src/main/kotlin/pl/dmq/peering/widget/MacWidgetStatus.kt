package pl.dmq.peering.widget

/** What the app last learned about a Mac outside a live session. Offline, not asleep: the relay only says the Mac is not registered with it. */
enum class MacReported { ONLINE, LOCKED, OFFLINE }

/** Where a report came from, since the relay cannot see a lock screen. */
enum class ReportSource { SESSION, RELAY_PRESENCE }

object MacReport {
    /** The state to store, or null to keep the stored one. */
    fun merge(stored: MacReported?, incoming: MacReported, source: ReportSource): MacReported? {
        if (source == ReportSource.RELAY_PRESENCE && incoming == MacReported.ONLINE && stored == MacReported.LOCKED) return null
        return incoming.takeIf { it != stored }
    }

    /** Most recently connected first, since a widget has room for a few. */
    fun ordered(computers: List<KnownComputer>): List<KnownComputer> =
        computers.sortedByDescending { it.lastConnectedAtMillis ?: Long.MIN_VALUE }
}

/** What a widget can truthfully say about a Mac: what is open now first, then what the app last stored. */
sealed interface MacWidgetStatus {
    val dateMillis: Long? get() = null

    data object InUse : MacWidgetStatus

    data object Connected : MacWidgetStatus

    data class Locked(override val dateMillis: Long?) : MacWidgetStatus

    data class Offline(override val dateMillis: Long?) : MacWidgetStatus

    data class LastConnected(override val dateMillis: Long) : MacWidgetStatus

    data object NeverConnected : MacWidgetStatus

    companion object {
        fun of(mac: KnownComputer, openIds: Set<String>, activeId: String?): MacWidgetStatus {
            val lastConnected = mac.lastConnectedAtMillis
            return when {
                mac.id == activeId -> InUse
                mac.id in openIds -> Connected
                mac.reported == MacReported.LOCKED -> Locked(mac.reportedAtMillis)
                mac.reported == MacReported.OFFLINE -> Offline(mac.reportedAtMillis)
                lastConnected != null -> LastConnected(lastConnected)
                else -> NeverConnected
            }
        }
    }
}
