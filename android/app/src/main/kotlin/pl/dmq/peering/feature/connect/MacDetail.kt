package pl.dmq.peering.feature.connect

/** The line under a computer's name. Which sentence is decided here; the card words it. */
sealed interface MacDetail {
    data class SharedName(val shortId: String) : MacDetail

    data class Open(val overLan: Boolean) : MacDetail

    data object Nearby : MacDetail

    data object Online : MacDetail

    data class NotReachable(val lastUsedMillis: Long?) : MacDetail

    data object RelayUnavailable : MacDetail

    data class LastUsed(val millis: Long) : MacDetail

    data object WillTryRelay : MacDetail

    data object LanOnly : MacDetail

    companion object {
        /** [relayRegistered] is what the relay said about this computer, null when it has not said. */
        fun of(
            row: HostRow,
            sharesName: Boolean,
            facts: MacFacts,
            relayRegistered: Boolean?,
            relayReachable: Boolean?,
        ): MacDetail = when {
            sharesName -> SharedName(row.id.take(SHORT_ID))
            row.status == HostStatus.Connected -> Open(overLan = row.route == HostRoute.Local)
            row.route == HostRoute.Local -> Nearby
            row.route == HostRoute.Relay -> Online
            relayRegistered == false -> NotReachable(facts.lastUsedMillis)
            relayReachable == false -> RelayUnavailable
            facts.lastUsedMillis != null -> LastUsed(facts.lastUsedMillis)
            facts.allowsRelay -> WillTryRelay
            else -> LanOnly
        }

        private const val SHORT_ID = 8
    }
}
