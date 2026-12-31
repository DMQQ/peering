package pl.dmq.peering.session.path

import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState

/**
 * Decides what a relayed QUIC session does about a path straight to the computer: when to ask the relay where it is, what to
 * knock on or probe, when to move onto a validated path and when to fall back. Pure; times are monotonic seconds.
 * [startsOnRelay] is false for a mover whose [relay] route is new and not yet moved onto; [leftSilent] says the path it leaves
 * had stopped answering, so the relay is held and that path rests.
 */
internal class DirectPathPolicy(
    val relay: PeerAddress,
    startsOnRelay: Boolean = true,
    private val leftSilent: Boolean = false,
    private val onTailnet: Boolean = false,
    private val standing: PathStanding = PathStanding(),
    now: Double,
) {
    private val schedule = DirectPathSchedule(now)
    private val probes = ProbeLedger()
    /** Where the relay saw the computer. */
    var lastKnownPeer: PeerAddress? = null
        private set
    private var announced: List<Candidate> = emptyList()
    var direct: PeerAddress? = null
        private set
    private var lastRefresh = now
    private var lastCandidateCheck = now
    private var verdictGiven = false
    private var relayPending = !startsOnRelay
    private var fellBackAt: Double? = null
    private var lastRenewAt: Double? = null
    /** The round trip of the path the connection is on, null while unmeasured. */
    private var inUseRoundTrip: Double? = null

    /** The path the connection was on when a new relay route was asked for. */
    private var carriedFrom: PeerAddress? = null

    /** Whether the fast rounds were restarted for a newly named address; once, since a NAT may name a new port on every ask. */
    private var hurried = false
    private val startedAt = now

    /** The kind of the path in use, null while on the relay. */
    val directKind: PathKind? get() = direct?.let(::kindOf)

    /** Seconds until the next [tick]. */
    val interval: Double get() = if (worthProbing().isEmpty()) DIRECT_CHECK_INTERVAL else schedule.intervalToNextProbe

    private fun kindOf(address: PeerAddress): PathKind =
        announced.firstOrNull { it.address == address }?.kind ?: Candidate.kindOf(address, PathKind.PUNCHED, onTailnet)

    private fun beats(peer: PeerAddress, current: PeerAddress?): Boolean = current == null || kindOf(peer).rank > kindOf(current).rank

    /** Addresses that would beat the path in use: any while on the relay, only a better ranked one while direct. */
    private fun worthProbing(): List<PeerAddress> {
        val current = direct ?: return announced.map { it.address } + listOfNotNull(lastKnownPeer)
        return announced.map { it.address }.filter { it != current && beats(it, current) }
    }

    /** What the connection measures on the path it is on, told before each look at the candidates. */
    fun pathInUse(peer: PeerAddress, roundTrip: Double?) {
        // Zero is a path not measured yet, not a fast one.
        inUseRoundTrip = roundTrip?.takeIf { it > 0 }
        if (relayPending && peer != relay) carriedFrom = peer
    }

    fun blocker(address: PeerAddress, now: Double): PathStanding.Blocker? = standing.blocker(address, kindOf(address), inUseRoundTrip, now)

    /** The move back to the relay is under way, so the silence it causes is not a dead computer. */
    fun isMovingToRelay(now: Double): Boolean {
        if (relayPending) return now - startedAt < MOVE_ALLOWANCE
        if (fellBackAt?.let { now - it < MOVE_ALLOWANCE } == true) return true
        return direct == null && lastRenewAt?.let { now - it < MOVE_ALLOWANCE } == true
    }

    /** Watches the path in use. Run every [DIRECT_CHECK_INTERVAL]: probing slows down, a dead path must not be noticed that late. */
    fun checkPath(now: Double, silence: Double?): List<PathAction> {
        if (relayPending) return emptyList()
        val actions = mutableListOf<PathAction>()
        if (direct != null && silence != null && silence > CarryOverPolicy.silenceBeforeCarrying(inUseRoundTrip)) actions += fallBack(now)
        val fellBack = fellBackAt
        if (direct == null && fellBack != null && silence != null &&
            silence > RELAY_STILL_SILENT_AFTER_FALLBACK && now - fellBack >= RELAY_STILL_SILENT_AFTER_FALLBACK
        ) {
            fellBackAt = null
            actions += renewIfDue(now)
        }
        // Not while on the LAN: a route kept alive there is relay time metered for nothing.
        if (now - lastRefresh >= RELAY_REFRESH_INTERVAL && directKind != PathKind.LAN) {
            lastRefresh = now
            actions += PathAction.RefreshRelayBinding
        }
        if (now - lastCandidateCheck >= CANDIDATE_RECHECK_INTERVAL) {
            lastCandidateCheck = now
            actions += PathAction.RecheckCandidates
        }
        return actions
    }

    fun tick(now: Double, silence: Double?): List<PathAction> {
        if (relayPending) return if (probes.failedRecently(relay, now)) emptyList() else listOf(PathAction.Probe(relay))
        val actions = checkPath(now, silence).toMutableList()
        val targets = worthProbing().filterNot { probes.failedRecently(it, now) }
        if (targets.isEmpty() && direct != null) return actions
        if (direct == null && schedule.asksRelayForPeerAddress(knowsPeer = lastKnownPeer != null)) actions += PathAction.AskRelay
        // The computer's NAT is opened toward the phone's public address only: a local one needs no knock.
        lastKnownPeer?.takeIf { direct == null }?.let { actions += PathAction.Knock(it) }
        actions += probesOrQuestions(targets, now)
        schedule.probeSent()
        if (direct == null && !verdictGiven && schedule.verdictIsDue(now)) {
            verdictGiven = true
            actions += PathAction.VerdictDue
        }
        return actions
    }

    /** Only an address that has earned the move is probed: a silent one would stall the live path. */
    private fun probesOrQuestions(targets: List<PeerAddress>, now: Double): List<PathAction> =
        targets.filter { probes.isFree(it, now) }.map { address ->
            if (blocker(address, now) == null) {
                probe(address)
            } else {
                standing.asked(address, now)
                PathAction.Echo(address)
            }
        }

    private fun probe(address: PeerAddress): PathAction {
        probes.started(address)
        return PathAction.Probe(address)
    }

    /** An answer from [address], [roundTrip] after its question: validation starts once the address has earned the move, which outside a hold-down is its first answer. */
    fun echoAnswered(address: PeerAddress, now: Double, roundTrip: Double? = null): List<PathAction> {
        if (relayPending) return emptyList()
        standing.answered(address, roundTrip, now)
        val wanted = address in worthProbing() && !probes.failedRecently(address, now) && probes.isFree(address, now)
        return if (wanted && blocker(address, now) == null) listOf(probe(address)) else emptyList()
    }

    /** quiche would not start validating [address], so it goes back to waiting for its turn. */
    fun probeRefused(address: PeerAddress, now: Double) = probes.refused(address, now)

    /** The relay's answer to where the computer is: null when it has not heard from it yet. */
    fun peerAddressAnswered(address: PeerAddress?): List<PathAction> {
        if (direct != null) return emptyList()
        if (address != null && address != lastKnownPeer && !hurried) {
            hurried = true
            schedule.hurry()
        }
        lastKnownPeer = address
        return listOf(PathAction.Report(address?.let { DirectPathState.Probing(it) } ?: DirectPathState.NoAddress))
    }

    /** An address learnt by an earlier mover, tried before the relay has answered. */
    fun remember(peer: PeerAddress) {
        if (direct == null && lastKnownPeer == null) lastKnownPeer = peer
    }

    /** The computer's announcement, which replaces the last one. */
    fun announcedAddresses(addresses: List<PeerAddress>) {
        val next = AnnouncedCandidates.of(addresses, onTailnet)
        // An address that arrives after the fast rounds are spent would otherwise wait for the slow schedule.
        if (direct == null && !announced.containsAll(next)) schedule.hurry()
        announced = next
    }

    fun validated(peer: PeerAddress, now: Double): List<PathAction> {
        if (relayPending) {
            if (peer != relay) return emptyList()
            relayPending = false
            if (leftSilent) standing.wentSilent(carriedFrom, now)
            return listOf(PathAction.Migrate(relay), PathAction.OnPath(PathKind.RELAY))
        }
        if (peer == relay) return emptyList()
        probes.settled(peer)
        if (!beats(peer, direct) || standing.restriction(peer, kindOf(peer), now) != null) return emptyList()
        direct = peer
        standing.movedOntoDirectPath(now)
        return listOf(PathAction.Migrate(peer), PathAction.Report(DirectPathState.Open(peer)), PathAction.OnPath(kindOf(peer)))
    }

    fun failedValidation(peer: PeerAddress, now: Double): List<PathAction> {
        if (peer == relay && relayPending) {
            // Probing a route the relay does not know this phone by every tick would keep the old path from sending.
            probes.failed(relay, now)
            return renewIfDue(now)
        }
        // The move back did not validate: the relay's route is not the one the phone is on.
        if (peer == relay && direct == null) return renewIfDue(now)
        return closed(peer, now)
    }

    fun closed(peer: PeerAddress, now: Double): List<PathAction> {
        if (peer != direct && peer != relay) {
            probes.failed(peer, now)
            standing.forget(peer)
        }
        return if (peer == direct) fallBack(now) else emptyList()
    }

    /** The phone's network changed: whatever path was proven belongs to the old one. */
    fun networkChanged(now: Double): List<PathAction> {
        schedule.restart(now)
        probes.clear()
        standing.networkChanged()
        hurried = false
        fellBackAt = null
        verdictGiven = false
        // A new route: the relay pins the old one to the old address for 25 s. The computer's public address is kept.
        direct = null
        lastRenewAt = now
        return listOf(PathAction.RenewRelay, PathAction.Report(DirectPathState.NotTried))
    }

    /** The relay is told the phone's address first, so the move back does not land on a stale route. */
    private fun fallBack(now: Double): List<PathAction> {
        val left = direct ?: return emptyList()
        direct = null
        probes.settled(left)
        standing.wentSilent(left, now)
        fellBackAt = now
        lastRefresh = now
        return listOf(PathAction.RefreshRelayBinding, PathAction.Migrate(relay), PathAction.OnPath(PathKind.RELAY))
    }

    private fun renewIfDue(now: Double): List<PathAction> {
        if (lastRenewAt?.let { now - it < RENEW_COOLDOWN } == true) return emptyList()
        lastRenewAt = now
        return listOf(PathAction.RenewRelay)
    }

    companion object {
        const val RELAY_REFRESH_INTERVAL = 10.0
        const val DIRECT_CHECK_INTERVAL = 0.25
        const val RELAY_STILL_SILENT_AFTER_FALLBACK = 1.5
        const val RENEW_COOLDOWN = 5.0
        const val CANDIDATE_RECHECK_INTERVAL = 60.0
        val MOVE_ALLOWANCE = CarryOverPolicy.MOVE_WINDOW_SECONDS
    }
}
