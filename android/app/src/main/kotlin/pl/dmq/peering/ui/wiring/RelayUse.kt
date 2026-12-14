package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord

/** True while the session in front of the phone is ready on the relay, the only path that spends relay time. */
internal fun relayInUse(sessions: Flow<ActiveSession?>): Flow<Boolean> = sessions.flatMapLatest { session ->
    session?.controller?.state?.map { state ->
        (state.phase as? SessionPhase.Ready)?.path == SessionRecord.Path.RELAY
    } ?: flowOf(false)
}.distinctUntilChanged()

/** Where a session stands as far as relay time goes. */
internal enum class RelayStanding { InUse, Redialling, NotInUse }

internal fun relayStanding(sessions: Flow<ActiveSession?>): Flow<RelayStanding> = sessions.flatMapLatest { session ->
    session?.controller?.state?.map { state ->
        when (val phase = state.phase) {
            is SessionPhase.Ready -> if (phase.path == SessionRecord.Path.RELAY) RelayStanding.InUse else RelayStanding.NotInUse
            is SessionPhase.Reconnecting -> RelayStanding.Redialling
            else -> RelayStanding.NotInUse
        }
    } ?: flowOf(RelayStanding.NotInUse)
}.distinctUntilChanged()

/** Judges when a relayed session has really ended: a redial in between is the same session, so it does not count. */
internal class RelayEndDetector {
    private var wasInUse = false

    /** True when [standing] ends a relayed session. */
    fun endedWith(standing: RelayStanding): Boolean = when (standing) {
        RelayStanding.InUse -> false.also { wasInUse = true }
        RelayStanding.Redialling -> false
        RelayStanding.NotInUse -> wasInUse.also { wasInUse = false }
    }
}
