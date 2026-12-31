package pl.dmq.peering.session.path

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.path.PathStanding.Blocker
import pl.dmq.peering.session.ports.PeerAddress

/** Tailnet, relay, tailnet, forward inside two seconds, each onto a path that had just gone silent or had answered once: what the mover must not do. */
class DirectPathHoldDownTest {
    private val tailnet = address("100.64.0.7:51515")
    private val forward = address("203.0.113.7:51515")
    private val standing = PathStanding()

    /** A question to [address] on every tick and its answer, a quarter second apart. Returns every probe the answers led to. */
    private fun keepAnswering(policy: DirectPathPolicy, address: PeerAddress, from: Double, seconds: Double): List<PathAction> =
        (0..(seconds * 4).toInt()).flatMap { step ->
            val now = from + step * 0.25
            policy.tick(now, 0.0).filterIsInstance<PathAction.Probe>() + policy.echoAnswered(address, now + 0.02, roundTrip = 0.02)
        }

    /** A session carried off the tailnet path it dialled, which is now on the relay. */
    private fun carried(leftSilent: Boolean): DirectPathPolicy {
        val policy = DirectPathPolicy(RELAY, startsOnRelay = false, leftSilent = leftSilent, onTailnet = true, standing = standing, now = 0.0)
        policy.announcedAddresses(listOf(tailnet, forward))
        policy.pathInUse(tailnet, roundTrip = 0.084)
        assertEquals(listOf(PathAction.Migrate(RELAY), PathAction.OnPath(PathKind.RELAY)), policy.validated(RELAY, 0.0))
        return policy
    }

    @Test
    fun aSessionCarriedOffASilentPathDoesNotGoStraightBackThoughQuicheStillHoldsItValidated() {
        val policy = carried(leftSilent = true)
        assertTrue(policy.echoAnswered(tailnet, 0.36, roundTrip = 0.08).isEmpty())
        assertTrue(policy.validated(tailnet, 0.36).isEmpty())
        assertNull(policy.direct)
        assertTrue(keepAnswering(policy, tailnet, from = 1.0, seconds = 8.5).isEmpty())
        assertEquals(Blocker.RESTING, policy.blocker(tailnet, 9.6))
        assertEquals(listOf(PathAction.Probe(tailnet)), keepAnswering(policy, tailnet, from = 9.75, seconds = 0.5))
    }

    @Test
    fun afterASilenceAnotherPathsFirstAnswerDoesNotMoveTheSessionThreeSecondsOfAnswersDo() {
        val policy = carried(leftSilent = true)
        assertTrue(policy.echoAnswered(forward, 0.36, roundTrip = 0.04).isEmpty())
        assertTrue(policy.validated(forward, 0.52).isEmpty())
        assertNull(policy.direct)

        assertTrue(keepAnswering(policy, forward, from = 0.5, seconds = 2.75).isEmpty())
        assertEquals(listOf(PathAction.Probe(forward)), keepAnswering(policy, forward, from = 3.5, seconds = 0.25))
        assertEquals(PathAction.Migrate(forward), policy.validated(forward, 3.9).first())
    }

    @Test
    fun aSessionCarriedAsAPrecautionReturnsToItsPathOnTheFirstAnswer() {
        val policy = carried(leftSilent = false)
        assertEquals(listOf(PathAction.Probe(tailnet)), policy.echoAnswered(tailnet, 0.3, roundTrip = 0.08))
        assertEquals(PathAction.Migrate(tailnet), policy.validated(tailnet, 0.4).first())
    }

    @Test
    fun aDirectPathThatWentSilentRestsAndTheSessionWaitsOnTheRelayForProofFromAnyOther() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC, forward))
        assertEquals(listOf(PathAction.Probe(LAN_MAC)), policy.echoAnswered(LAN_MAC, 0.0))
        policy.validated(LAN_MAC, 0.0)
        assertTrue(PathAction.Migrate(RELAY) in policy.checkPath(20.0, silence = 2.0))

        assertTrue(policy.echoAnswered(LAN_MAC, 20.3, roundTrip = 0.003).isEmpty())
        assertTrue(policy.echoAnswered(forward, 20.3, roundTrip = 0.03).isEmpty())
        assertEquals(Blocker.RESTING, policy.blocker(LAN_MAC, 29.0))
        assertEquals(Blocker.UNPROVEN, policy.blocker(forward, 20.3))
    }

    @Test
    fun aSecondBetterPathWaitsTenSecondsAfterTheFirstMoveTheLanDoesNot() {
        val policy = DirectPathPolicy(RELAY, onTailnet = true, now = 0.0)
        policy.announcedAddresses(listOf(tailnet, forward, LAN_MAC))
        assertEquals(listOf(PathAction.Probe(tailnet)), policy.echoAnswered(tailnet, 0.0))
        policy.validated(tailnet, 0.0)

        assertTrue(policy.echoAnswered(forward, 2.0).isEmpty())
        assertTrue(policy.validated(forward, 2.0).isEmpty())
        assertEquals(tailnet, policy.direct)
        assertEquals(listOf(PathAction.Probe(forward)), policy.echoAnswered(forward, 11.0))

        assertEquals(listOf(PathAction.Probe(LAN_MAC)), policy.echoAnswered(LAN_MAC, 2.0))
        assertEquals(PathAction.Migrate(LAN_MAC), policy.validated(LAN_MAC, 2.0).first())
    }

    @Test
    fun anAddressThatAnswersClearlySlowerThanThePathInUseIsAskedAgainNotValidated() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.pathInUse(RELAY, roundTrip = 0.1)
        assertTrue(policy.echoAnswered(LAN_MAC, 0.0, roundTrip = 0.32).isEmpty())
        val next = policy.tick(0.25, 0.0)
        assertTrue(PathAction.Echo(LAN_MAC) in next)
        assertFalse(PathAction.Probe(LAN_MAC) in next)
        assertEquals(Blocker.SLOWER, policy.blocker(LAN_MAC, 0.25))
    }

    @Test
    fun aRoundTripOfZeroIsAPathNotMeasuredYetNotAFastOne() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.pathInUse(RELAY, roundTrip = 0.0)
        assertEquals(listOf(PathAction.Probe(LAN_MAC)), policy.echoAnswered(LAN_MAC, 0.0, roundTrip = 0.32))
    }

    @Test
    fun arrivingOnALanThatAnswersWellIsInstant() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.pathInUse(RELAY, roundTrip = 0.11)
        assertEquals(listOf(PathAction.Probe(LAN_MAC)), policy.echoAnswered(LAN_MAC, 0.0, roundTrip = 0.004))
        assertEquals(PathAction.Migrate(LAN_MAC), policy.validated(LAN_MAC, 0.0).first())
    }

    @Test
    fun aSlowDirectPathIsGivenItsRoundTripsSilenceBeforeTheRelay() {
        val policy = dialer()
        policy.peerAddressAnswered(forward)
        policy.validated(forward, 0.0)
        policy.pathInUse(forward, roundTrip = 0.42)
        assertFalse(PathAction.Migrate(RELAY) in policy.checkPath(20.0, silence = 2.6))
        assertTrue(PathAction.Migrate(RELAY) in policy.checkPath(20.0, silence = 2.7))
    }

    @Test
    fun whatAMoverLearntGoesToTheOneThatReplacesIt() {
        carried(leftSilent = true)
        val next = DirectPathPolicy(RELAY, onTailnet = true, standing = standing, now = 2.0)
        next.announcedAddresses(listOf(tailnet, forward))
        assertTrue(next.echoAnswered(tailnet, 3.0, roundTrip = 0.08).isEmpty())
        assertEquals(Blocker.RESTING, next.blocker(tailnet, 3.0))
    }
}
