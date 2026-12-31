package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PathChange
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathSockets
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState
import kotlin.math.min

/**
 * Runs a [DirectPathPolicy] against one relayed connection. Confined to the connection's thread: the owner reaches it
 * through [pl.dmq.peering.session.ports.DirectPaths.post]. [onUpdate] is called on that thread.
 */
class DirectPathMover(
    private val startsOnRelay: Boolean,
    private val onTailnet: Boolean,
    private val leftSilent: Boolean = false,
    /** What was learnt about the computer's addresses, shared with the mover that replaces this one: a new route must not wipe a path's rest. */
    internal val standing: PathStanding = PathStanding(),
    private val onUpdate: (PathUpdate) -> Unit,
) : PathDriver {
    private var policy: DirectPathPolicy? = null
    private var announced: List<PeerAddress> = emptyList()
    private var remembered: PeerAddress? = null
    private var restartPending = false
    private var nextTickAt = 0.0
    private var nextWatchAt = 0.0
    private var now = 0.0
    private var reportedRefusal = false

    /** Read from the session's thread: the silence while this is true is the move, not the computer's. */
    @Volatile
    var isMovingToRelay = !startsOnRelay
        private set

    /** For the mover that replaces this one. */
    @Volatile
    var lastKnownPeer: PeerAddress? = null
        private set

    /** The computer's announcement of where it can be reached besides the relay. */
    fun announced(addresses: List<String>) {
        announced = addresses.mapNotNull(Candidate::parse)
        policy?.announcedAddresses(announced)
    }

    fun remember(peer: PeerAddress) {
        remembered = peer
        lastKnownPeer = peer
        policy?.remember(peer)
    }

    fun peerAddressAnswered(address: PeerAddress?) {
        val answer = address?.let { AddressScope.canonical(it.host)?.let { host -> PeerAddress(host, it.port) } }
        if (address != null && answer == null) {
            onUpdate(PathUpdate.Report(DirectPathState.AddressUnusable(address)))
            return
        }
        val policy = policy ?: return
        for (action in policy.peerAddressAnswered(answer)) if (action is PathAction.Report) onUpdate(PathUpdate.Report(action.state))
        lastKnownPeer = policy.lastKnownPeer
    }

    fun networkChanged() {
        restartPending = true
    }

    override fun onPathChange(change: PathChange, peer: PeerAddress, sockets: PathSockets) {
        val policy = policy ?: return
        val address = canonical(peer)
        val actions = when (change) {
            PathChange.VALIDATED -> policy.validated(address, now)
            PathChange.FAILED_VALIDATION -> policy.failedValidation(address, now)
            PathChange.CLOSED -> policy.closed(address, now)
        }
        perform(actions, sockets, policy)
        isMovingToRelay = policy.isMovingToRelay(now)
    }

    override fun drive(sockets: PathSockets, now: Double): Double {
        this.now = now
        val policy = policy ?: start(sockets, now) ?: return IDLE
        if (restartPending) {
            restartPending = false
            nextTickAt = now
            perform(policy.networkChanged(now), sockets, policy)
        }
        val replies = sockets.takeEchoReplies()
        if (replies.isNotEmpty() || now >= min(nextTickAt, nextWatchAt)) {
            sockets.pathInUse?.let { policy.pathInUse(canonical(it.peer), it.roundTripSeconds) }
        }
        for (reply in replies) perform(policy.echoAnswered(canonical(reply.address), now, reply.roundTripSeconds), sockets, policy)
        if (now >= nextTickAt) {
            perform(policy.tick(now, sockets.silence), sockets, policy)
            nextTickAt = now + policy.interval
            nextWatchAt = now + DirectPathPolicy.DIRECT_CHECK_INTERVAL
        } else if (now >= nextWatchAt) {
            perform(policy.checkPath(now, sockets.silence), sockets, policy)
            nextWatchAt = now + DirectPathPolicy.DIRECT_CHECK_INTERVAL
        }
        isMovingToRelay = policy.isMovingToRelay(now)
        return (min(nextTickAt, nextWatchAt) - now).coerceAtLeast(0.0)
    }

    private fun start(sockets: PathSockets, now: Double): DirectPathPolicy? {
        val relay = sockets.relay ?: return null
        return DirectPathPolicy(canonical(relay), startsOnRelay, leftSilent, onTailnet, standing = standing, now = now).also {
            it.announcedAddresses(announced)
            remembered?.let(it::remember)
            policy = it
            nextTickAt = now
        }
    }

    private fun canonical(address: PeerAddress): PeerAddress =
        AddressScope.canonical(address.host)?.let { PeerAddress(it, address.port) } ?: address

    private fun perform(actions: List<PathAction>, sockets: PathSockets, policy: DirectPathPolicy) {
        for (action in actions) {
            when (action) {
                is PathAction.Probe -> probe(action.address, sockets, policy)
                is PathAction.Echo -> sockets.echo(action.address)
                is PathAction.Knock -> sockets.knock(action.address)
                is PathAction.Migrate -> migrate(action.address, sockets, policy)
                PathAction.RefreshRelayBinding -> sockets.refreshRelayBinding()
                PathAction.AskRelay -> onUpdate(PathUpdate.AskRelay)
                is PathAction.Report -> onUpdate(PathUpdate.Report(action.state))
                PathAction.VerdictDue -> onUpdate(PathUpdate.VerdictDue)
                is PathAction.OnPath -> onUpdate(PathUpdate.OnPath(action.kind))
                PathAction.RenewRelay -> onUpdate(PathUpdate.RenewRelay)
                PathAction.RecheckCandidates -> onUpdate(PathUpdate.RecheckCandidates)
            }
        }
    }

    private fun probe(address: PeerAddress, sockets: PathSockets, policy: DirectPathPolicy) {
        // quiche raises Validated once, so probing a path it already validated would never answer.
        if (sockets.isValidated(address)) {
            perform(policy.validated(address, now), sockets, policy)
        } else if (!sockets.probe(address)) {
            policy.probeRefused(address, now)
            if (!reportedRefusal) onUpdate(PathUpdate.ProbeRefused(sockets.spareIds))
            reportedRefusal = true
        }
    }

    private fun migrate(address: PeerAddress, sockets: PathSockets, policy: DirectPathPolicy) {
        if (sockets.migrate(address)) return
        // The session is still on the path being left: for a move back to the relay, a new route is the way out.
        if (address == policy.relay) onUpdate(PathUpdate.RenewRelay)
    }

    private companion object {
        /** A connection with no relay has no paths to move between. */
        const val IDLE = 1.0
    }
}
