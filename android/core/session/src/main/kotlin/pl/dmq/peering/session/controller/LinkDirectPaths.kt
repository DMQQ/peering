package pl.dmq.peering.session.controller

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.wire.Frame
import kotlin.time.Duration.Companion.milliseconds

/** What one link does about a path straight to the computer: [lane] probes beside a TCP session, [quic] moves a QUIC one. */
internal class LinkDirectPaths(
    private val lane: DirectPathRunner?,
    private val quic: RelayedQuicPath?,
    private val liveness: LivenessMonitor,
    private val silence: SilenceWatch,
    private val send: (Frame) -> Unit,
) {
    init {
        quic?.onMoved = ::followMovedPath
    }

    val state: DirectPathState? get() = quic?.state ?: lane?.prober?.state

    val laneOpen: Boolean get() = lane?.prober?.state is DirectPathState.Open

    val movedPath: PathKind? get() = quic?.movedPath

    val isMovingToRelay: Boolean get() = quic?.isMovingToRelay == true

    fun onForeignDatagram(source: PeerAddress, bytes: ByteArray) {
        lane?.onForeignDatagram(source, bytes)
    }

    fun announced(addresses: List<String>) {
        quic?.announced(addresses)
    }

    /** Null when no QUIC path takes a network change; otherwise whether it did. */
    fun followNetwork(): Boolean? {
        val followed = quic?.networkChanged() ?: return null
        // The move is a new path to judge: the silence it causes must not end the session before the move has had its turn.
        if (followed) liveness.resetSilence()
        return followed
    }

    private fun followMovedPath(kind: PathKind, previous: PathKind) {
        if (kind == PathKind.RELAY) liveness.resetSilence()
        if (previous == PathKind.RELAY) silence.noteMove(ontoRelay = false, awaitsValidation = false)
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
