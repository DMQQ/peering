package pl.dmq.peering.session.controller

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.AddressScope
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
 * The session's side of moving a QUIC connection between paths: it asks the relay where the computer is, asks for a route when
 * there is none or the old one is stale, and tells the computer where the phone is. A session dialled straight to the computer
 * has no mover until it is carried onto the relay. Confined to the session's dispatcher; the mover is not.
 */
internal class QuicSessionPath(
    private val hello: ServerHello,
    private val dialled: PathKind,
    private val paths: DirectPaths,
    private val relay: RelayPorts,
    private val ports: SessionPorts,
    private var token: ByteArray,
    private val send: (Frame) -> Unit,
    private val note: (String) -> Unit,
    private val onCarriedOntoRelay: () -> Unit,
) {
    private var attempt: DirectPathState = DirectPathState.NotTried

    /** What the attempt at a direct path came to; null while the session is on the straight path it dialled. */
    val state: DirectPathState? get() = attempt.takeIf { mover != null || dialled == PathKind.RELAY }

    /** Null until the connection has moved. */
    var movedPath: PathKind? = null
        private set

    /** Whether a session dialled straight to the computer has gone through the relay, which counts its time from then on. */
    var isCarriedOntoRelay = false
        private set

    /** Hears the new path, the one before, and when the move began if it is a carry the computer has to follow. */
    var onMoved: (PathKind, previous: PathKind, carryBegan: Double?) -> Unit = { _, _, _ -> }

    /** Each with the mover it came from: none for a session that has not been carried yet. */
    private val updates = Channel<Pair<DirectPathMover?, PathUpdate>>(Channel.UNLIMITED)
    private var mover: DirectPathMover? = null
    private var announced: List<String> = emptyList()
    private var sentCandidates: List<String>? = null
    private var renewing = false
    private var allowanceSpent = false
    private var moveStartedAt: Double? = null

    /** The path being left had stopped answering; until the relay is reached, for every route asked for on the way. */
    private var leftSilent = false

    /** The network moved while a route was being asked for over the old one. */
    private var asksAgain = false
    private var foundNoRouteAt: Double? = null

    val isMovingToRelay: Boolean get() = mover?.isMovingToRelay == true

    /** The computer's announcement of where it can be reached besides the relay. */
    fun announced(addresses: List<String>) {
        announced = addresses
        val current = mover ?: return
        paths.post { current.announced(addresses) }
    }

    /** Null with no mover to tell; false when no socket can be opened on the new network, which leaves the session to its silence checks. */
    fun networkChanged(): Boolean? {
        val current = mover ?: if (dialled == PathKind.RELAY) return paths.openNewSocket() else return null
        if (!paths.openNewSocket()) return false
        paths.post { current.networkChanged() }
        return true
    }

    /** Whether a silence may start [carryOver]: not while a move is under way, nor again after the relay gave no route until the computer has answered. */
    fun mayLeaveSilentPath(lastReplyAt: Double?): Boolean {
        if (!canCarryOver || renewing || isMoving()) return false
        return foundNoRouteAt?.let { (lastReplyAt ?: 0.0) > it } ?: true
    }

    private val canCarryOver get() = dialled != PathKind.RELAY && mover == null && !allowanceSpent

    /** Moves a session dialled straight to the computer onto a relay route, with no new handshake. False for one that cannot be. */
    fun carryOver(leavesSilence: Boolean): Boolean {
        if (!canCarryOver) return false
        leftSilent = leftSilent || leavesSilence
        if (renewing) asksAgain = true else updates.trySend(null to PathUpdate.RenewRelay)
        return true
    }

    private fun isMoving() = CarryOverPolicy.isMoving(moveStartedAt, ports.clock.monotonicSeconds())

    suspend fun run() = coroutineScope {
        if (dialled == PathKind.RELAY) {
            startMover(startsOnRelay = true)
            announceCandidates()
        }
        for ((from, update) in updates) {
            if (from === mover) handle(update)
        }
    }

    private suspend fun startMover(startsOnRelay: Boolean) {
        val onTailnet = HostCandidates.onTailnet(ports.phoneAddresses().interfaces)
        lateinit var next: DirectPathMover
        next = DirectPathMover(startsOnRelay, onTailnet, leftSilent, mover?.standing ?: PathStanding()) { updates.trySend(next to it) }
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
            PathUpdate.VerdictDue -> report(attempt.verdict())
            is PathUpdate.OnPath -> moved(update.kind)
            PathUpdate.RenewRelay -> renew()
            PathUpdate.RecheckCandidates -> announceCandidates(onlyIfChanged = true)
            is PathUpdate.ProbeRefused -> note("a path probe was refused with ${update.spareIds} spare connection id(s)")
        }
    }

    private fun report(outcome: DirectPathState) {
        attempt = attempt.updated(outcome) ?: return
        note("direct path: ${attempt.javaClass.simpleName}")
    }

    private fun moved(kind: PathKind) {
        val previous = movedPath ?: dialled
        if (kind == previous) return
        movedPath = kind
        note("path: $previous -> $kind")
        // A direct path falling back to the relay route the computer already uses is not a move it has to follow.
        val isCarry = kind == PathKind.RELAY && (previous == PathKind.LAN || previous == dialled) && isMoving()
        if (kind == PathKind.RELAY) reachedRelay()
        onMoved(kind, previous, moveStartedAt.takeIf { isCarry })
    }

    private fun reachedRelay() {
        leftSilent = false
        if (dialled == PathKind.RELAY || isCarriedOntoRelay) return
        isCarriedOntoRelay = true
        onCarriedOntoRelay()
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
        moveStartedAt = ports.clock.monotonicSeconds()
        launch {
            var found = false
            try {
                takeNewRoute()
                found = true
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
            if (!found) foundNoRoute()
            asksAgain = false
        }
    }

    /** A move that never reached the relay must not hold back the next one. */
    private fun foundNoRoute() {
        moveStartedAt = null
        if (asksAgain) {
            updates.trySend(mover to PathUpdate.RenewRelay)
            return
        }
        leftSilent = false
        foundNoRouteAt = ports.clock.monotonicSeconds()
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

        /** Only a QUIC session on the relay, or one that [mayUseRelay], has a path to move to. */
        fun over(
            hello: ServerHello,
            route: OpenedRoute,
            ports: SessionPorts,
            send: (Frame) -> Unit,
            note: (String) -> Unit,
            mayUseRelay: Boolean,
            onCarriedOntoRelay: () -> Unit,
        ): QuicSessionPath? {
            if (route.path != SessionRecord.Path.RELAY && !mayUseRelay) return null
            val paths = route.transport.directPaths ?: return null
            val relay = ports.relay ?: return null
            return QuicSessionPath(hello, dialledKind(route), paths, relay, ports, route.videoToken, send, note, onCarriedOntoRelay)
        }

        private fun dialledKind(route: OpenedRoute): PathKind = when {
            route.path == SessionRecord.Path.RELAY -> PathKind.RELAY
            AddressScope.isInTailnetRange(route.videoPeer.host) -> PathKind.TAILNET
            else -> PathKind.LAN
        }
    }
}
