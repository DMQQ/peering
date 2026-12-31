package pl.dmq.peering.widget

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.relay.RelayAnswers
import pl.dmq.peering.session.unlock.MacUnlockGate
import pl.dmq.peering.ui.wiring.ActiveSession

/** When each Mac was last connected to, from the session history. */
internal fun lastConnectedMillis(records: List<SessionRecord>): Map<String, Long> =
    records.groupBy { it.hostId }.mapValues { (_, runs) -> runs.maxOf { it.startedAt } }

/** The computer connected to most recently. */
internal fun lastComputer(records: List<SessionRecord>): String? = records.maxByOrNull { it.startedAt }?.hostId

/** What is learned about the Macs from one source at one moment. */
internal data class MacReports(val states: Map<String, MacReported>, val source: ReportSource)

/** A ready session sees the lock screen; the relay only sees whether the Mac is registered. */
@OptIn(ExperimentalCoroutinesApi::class)
internal fun macReports(open: Flow<List<ActiveSession>>, relay: Flow<RelayAnswers>): Flow<MacReports> {
    val fromSessions = open.flatMapLatest { sessions ->
        if (sessions.isEmpty()) flowOf() else merge(*sessions.map(::sessionReports).toTypedArray())
    }
    val fromRelay = relay.map { answers ->
        MacReports(answers.hosts.mapValues { if (it.value) MacReported.ONLINE else MacReported.OFFLINE }, ReportSource.RELAY_PRESENCE)
    }
    return merge(fromSessions, fromRelay)
}

private fun sessionReports(session: ActiveSession): Flow<MacReports> = session.controller.state
    .map { state ->
        val hostId = session.target.hostId?.takeIf { state.phase is SessionPhase.Ready } ?: return@map emptyMap()
        mapOf(hostId to if (MacUnlockGate.isLocked(state.hostNotice)) MacReported.LOCKED else MacReported.ONLINE)
    }
    .distinctUntilChanged()
    .map { MacReports(it, ReportSource.SESSION) }
