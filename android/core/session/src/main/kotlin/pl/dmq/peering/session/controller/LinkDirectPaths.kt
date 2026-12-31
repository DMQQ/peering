package pl.dmq.peering.session.controller

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.wire.Frame
import kotlin.time.Duration.Companion.milliseconds

/** What one link does about a path straight to the computer: [lane] probes beside a TCP session, [quic] moves a QUIC one on [route]. */
internal class LinkDirectPaths(
    private val lane: DirectPathRunner?,
    private val quic: QuicSessionPath?,
    private val route: OpenedRoute,
    private val liveness: LivenessMonitor,
    private val silence: SilenceWatch,
    private val send: (Frame) -> Unit,
) {
    init {
        quic?.onMoved = ::followMovedPath
    }

    val state: DirectPathState? get() = quic?.state ?: lane?.prober?.state

    private val laneOpen: Boolean get() = lane?.prober?.state is DirectPathState.Open

    /** The route as the relay counts it: a session carried onto the relay is a relayed one from then on. */
    val path: SessionRecord.Path
        get() = when {
            laneOpen -> SessionRecord.Path.DIRECT
            quic?.isCarriedOntoRelay == true -> SessionRecord.Path.RELAY
            else -> route.path
        }

    val movedPath: PathKind? get() = quic?.movedPath

    /** Whether the connection is on the local network, or has never moved off the path it dialled. */
    val isOnDialledNetwork: Boolean get() = movedPath.let { it == null || it == PathKind.LAN }

    val isMovingToRelay: Boolean get() = quic?.isMovingToRelay == true

    fun onForeignDatagram(source: PeerAddress, bytes: ByteArray) {
        lane?.onForeignDatagram(source, bytes)
    }

    fun announced(addresses: List<String>) {
        quic?.announced(addresses)
    }

    /** Asks the connection to follow the phone onto its new network; false when it cannot and the usual reconnect applies. */
    fun followNetwork(): Boolean {
        quic?.networkChanged()?.let { followed ->
            // The move is a new path to judge: the silence it causes must not end the session before the move has had its turn.
            if (followed) liveness.resetSilence()
            return followed
        }
        // Noted first: the link thread may report the new path validated before followNetwork returns.
        silence.noteMove(ontoRelay = route.path == SessionRecord.Path.RELAY, awaitsValidation = route.transport.reportsPathValidation)
        if (!route.transport.followNetwork()) {
            silence.cancelMove()
            return false
        }
        // The computer may not be on this network at all, and the relay reaches it from any.
        carryOver(leavesSilence = false)
        // The answer to this ping is what the move is judged by, so it must not wait for the next ping tick.
        send(liveness.nextPing())
        return true
    }

    /** A session whose dialled path has stopped carrying the computer's answers moves now, before the silence ends it. */
    fun leaveSilentPath() {
        if (quic?.mayLeaveSilentPath(liveness.lastPongAtSeconds) != true) return
        if (silence.reasonToLeavePath() != null) carryOver(leavesSilence = true)
    }

    private fun carryOver(leavesSilence: Boolean) {
        if (quic?.carryOver(leavesSilence) == true) silence.moveStarts()
    }

    private fun followMovedPath(kind: PathKind, previous: PathKind, carryBegan: Double?) {
        silence.moved(ontoRelay = kind == PathKind.RELAY, arms = carryBegan != null || previous == PathKind.RELAY, carryBegan)
        // Asked now rather than at the next second's ping: the move is judged by the answer.
        send(liveness.nextPing())
    }

    fun CoroutineScope.serve(ended: CompletableDeferred<LinkEnd>, note: (String) -> Unit, clock: Clock) {
        lane?.let { runner ->
            launchLinkTask(ended, note) {
                while (true) {
                    delay(PROBE_INTERVAL)
                    runner.tick(clock.monotonicSeconds())
                }
            }
        }
        quic?.let { path -> launchLinkTask(ended, note) { path.run() } }
    }

    private companion object {
        val PROBE_INTERVAL = 250.milliseconds
    }
}
