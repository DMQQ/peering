package pl.dmq.peering.session.controller

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.DirectPathMover
import pl.dmq.peering.session.path.HostCandidates
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.path.PathStanding
import pl.dmq.peering.session.path.PathUpdate
import pl.dmq.peering.session.ports.DirectPaths
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState
import pl.dmq.peering.session.relay.RelayConnect
import pl.dmq.peering.session.relay.RelaySessionException
import pl.dmq.peering.wire.DirectCandidates
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.WireJson
import kotlin.time.Duration.Companion.seconds

/**
 * The session's side of moving a relayed QUIC connection: it asks the relay where the computer is, asks for a new route when
 * the old one is stale, and tells the computer where the phone is. Confined to the session's dispatcher; the mover is not.
 */
internal class RelayedQuicPath(
    private val hello: ServerHello,
    private val paths: DirectPaths,
    private val relay: RelayPorts,
    private val ports: SessionPorts,
    private var token: ByteArray,
    private val send: (Frame) -> Unit,
    private val note: (String) -> Unit,
) {
    var state: DirectPathState = DirectPathState.NotTried
        private set

    /** Null until the connection has moved. */
    var movedPath: PathKind? = null
        private set

    var onMoved: (PathKind, previous: PathKind) -> Unit = { _, _ -> }

    private val updates = Channel<Pair<DirectPathMover, PathUpdate>>(Channel.UNLIMITED)
    private var mover: DirectPathMover? = null
    private var announced: List<String> = emptyList()
    private var sentCandidates: List<String>? = null
    private var renewing = false
    private var allowanceSpent = false

    val isMovingToRelay: Boolean get() = mover?.isMovingToRelay == true

    /** The computer's announcement of where it can be reached besides the relay. */
    fun announced(addresses: List<String>) {
        announced = addresses
        val current = mover ?: return
        paths.post { current.announced(addresses) }
    }

    /** False when no socket can be opened on the new network, which leaves the session to its silence checks. */
    fun networkChanged(): Boolean {
        if (!paths.openNewSocket()) return false
        val current = mover ?: return true
        paths.post { current.networkChanged() }
        return true
    }

    suspend fun run() = coroutineScope {
        startMover(startsOnRelay = true)
        announceCandidates()
        for ((from, update) in updates) {
            if (from === mover) handle(update)
        }
    }

    private suspend fun startMover(startsOnRelay: Boolean) {
        val onTailnet = HostCandidates.onTailnet(ports.phoneAddresses().interfaces)
        lateinit var next: DirectPathMover
        next = DirectPathMover(startsOnRelay, onTailnet, mover?.standing ?: PathStanding()) { updates.trySend(next to it) }
        // Told before the connection's thread has it.
        next.announced(announced)
        mover?.lastKnownPeer?.let(next::remember)
        mover = next
        paths.drive(next)
    }

    private suspend fun CoroutineScope.handle(update: PathUpdate) {
        when (update) {
            PathUpdate.AskRelay -> launch { askRelay() }
            is PathUpdate.Report -> report(update.state)
            PathUpdate.VerdictDue -> report(state.verdict())
            is PathUpdate.OnPath -> moved(update.kind)
            PathUpdate.RenewRelay -> renew()
            PathUpdate.RecheckCandidates -> announceCandidates(onlyIfChanged = true)
            is PathUpdate.ProbeRefused -> note("a path probe was refused with ${update.spareIds} spare connection id(s)")
        }
    }

    private fun report(outcome: DirectPathState) {
        state = state.updated(outcome) ?: return
        note("direct path: ${state.javaClass.simpleName}")
    }

    private fun moved(kind: PathKind) {
        val previous = movedPath ?: PathKind.RELAY
        if (kind == previous) return
        movedPath = kind
        note("path: $previous -> $kind")
        onMoved(kind, previous)
    }

    private suspend fun askRelay() {
        val asking = mover ?: return
        val address = discoverPeer()
        paths.post { asking.peerAddressAnswered(address) }
    }

    private suspend fun discoverPeer(): PeerAddress? = try {
        withTimeoutOrNull(ASK_TIMEOUT) { connect().discoverPeer(token, attempts = 1) }
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (failure: Exception) {
        null
    }

    private fun CoroutineScope.renew() {
        if (renewing || allowanceSpent) return
        renewing = true
        launch {
            try {
                takeNewRoute()
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (failure: RelaySessionException) {
                // A spent allowance stays spent for the session.
                allowanceSpent = failure == RelaySessionException.QuotaExceeded
                note("no new relay route: $failure")
            } catch (failure: Exception) {
                note("no new relay route: ${failure.javaClass.simpleName}")
            } finally {
                renewing = false
            }
        }
    }

    private suspend fun takeNewRoute() {
        val session = connect().requestSession(hello.serverID, ports.identity.clientId, relay.entitlement())
        session.remainingSeconds?.let(relay.onRemainingSeconds)
        token = session.videoTokenBytes
        paths.useRelay(session.video, token, session.control)
        startMover(startsOnRelay = false)
        // The computer drops its list with the old path.
        announceCandidates()
    }

    private suspend fun announceCandidates(onlyIfChanged: Boolean = false) {
        if (hello.acceptsClientCandidates != true) return
        val own = ports.phoneAddresses()
        val addresses = HostCandidates.select(own.interfaces, paths.localPort, own.sendingFrom)
        if (onlyIfChanged && addresses == sentCandidates) return
        sentCandidates = addresses
        val payload = WireJson.encodeToString(DirectCandidates.serializer(), DirectCandidates(addresses))
        send(Frame(MessageKind.DirectCandidates, payload.toByteArray(Charsets.UTF_8)))
    }

    private fun connect() = RelayConnect(relay.signalling, ports.identity, ports.clock)

    companion object {
        private val ASK_TIMEOUT = 2.seconds

        /** Only a QUIC session that goes through the relay has a path to move to. */
        fun over(
            hello: ServerHello,
            route: OpenedRoute,
            ports: SessionPorts,
            send: (Frame) -> Unit,
            note: (String) -> Unit,
        ): RelayedQuicPath? {
            if (route.path != SessionRecord.Path.RELAY) return null
            val paths = route.transport.directPaths ?: return null
            val relay = ports.relay ?: return null
            return RelayedQuicPath(hello, paths, relay, ports, route.videoToken, send, note)
        }
    }
}
