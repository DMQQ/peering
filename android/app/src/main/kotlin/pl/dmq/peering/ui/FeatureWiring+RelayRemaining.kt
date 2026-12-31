package pl.dmq.peering.ui

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.launch
import pl.dmq.peering.DebugLog
import pl.dmq.peering.SessionFactory
import pl.dmq.peering.feature.paywall.RelayRemainingAsker
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.relay.PlanStanding
import pl.dmq.peering.ui.wiring.processForeground
import pl.dmq.peering.ui.wiring.RelayEndDetector
import pl.dmq.peering.ui.wiring.relayStanding

private const val MILLIS_PER_SECOND = 1_000.0

/** Asks the relay for the time left at launch, at each return to the app and when a relayed session ends. */
internal fun FeatureWiring.followRelayRemaining(sessions: SessionFactory, scope: CoroutineScope) {
    val relay = sessions.newRelayConnect(sessions.newRelaySignalling())
    val asker = RelayRemainingAsker(
        isMetered = { plan.value != PlanStanding.PAID },
        pairedHosts = { sessions.pins.hostIds() },
        lastConnectedAtSeconds = {
            sessionRecords.history.records.groupBy { it.hostId }.mapValues { (_, runs) -> runs.maxOf { it.startedAt } / MILLIS_PER_SECOND }
        },
        relayedSessionLive = {
            val phase = holder.active.value?.controller?.state?.value?.phase
            (phase as? SessionPhase.Ready)?.path == SessionRecord.Path.RELAY
        },
        nowSeconds = { clock.unixSeconds().toDouble() },
        ask = { hostId -> relay.remainingSeconds(hostId, sessions.identity.clientId, billing.entitlement()) },
        onRemaining = relayAllowance::relayReportedRemaining,
        onFailure = { DebugLog.d("RelayRemaining") { "no figure from the relay: $it" } },
    )
    val detector = RelayEndDetector()
    val ended = relayStanding(holder.active).filter(detector::endedWith)
    scope.launch {
        merge(processForeground().filter { it }.map { Unit }, ended.map { Unit }).collect { asker.askIfDue() }
    }
}
