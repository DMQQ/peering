package pl.dmq.peering.session.path

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.relay.DirectPathState

class DirectPathPolicyTest {
    private val relayAgain = listOf(PathAction.RefreshRelayBinding, PathAction.Migrate(RELAY), PathAction.OnPath(PathKind.RELAY))

    @Test
    fun thePhoneProbesTheAddressTheRelayNamedAndMovesOntoItOnceItValidates() {
        val policy = dialer()
        assertEquals(listOf(PathAction.AskRelay), policy.tick(0.0, null))
        assertEquals(listOf(PathAction.Report(DirectPathState.Probing(PEER))), policy.peerAddressAnswered(PEER))
        assertEquals(listOf(PathAction.Knock(PEER), PathAction.Echo(PEER)), policy.tick(0.0, null))
        assertEquals(listOf(PathAction.Probe(PEER)), policy.echoAnswered(PEER, 0.0))
        assertEquals(
            listOf(PathAction.Migrate(PEER), PathAction.Report(DirectPathState.Open(PEER)), PathAction.OnPath(PathKind.PUNCHED)),
            policy.validated(PEER, 0.0),
        )
        assertEquals(PEER, policy.direct)
    }

    @Test
    fun theRelaysOwnPathValidatingIsNotADirectPath() {
        val policy = dialer()
        assertTrue(policy.validated(RELAY, 0.0).isEmpty())
        assertNull(policy.direct)
    }

    @Test
    fun aDirectPathThatGoesSilentFallsBackToTheRelayAndTellsItWhereThePhoneIsFirst() {
        val policy = dialer()
        policy.validated(PEER, 0.0)
        assertTrue(policy.tick(0.0, 0.5).isEmpty())
        assertEquals(relayAgain, policy.tick(0.0, 3.0).take(3))
        assertNull(policy.direct)
    }

    @Test
    fun silenceIsWatchedBetweenProbeRounds() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.validated(PEER, 0.0)
        repeat(DirectPathSchedule.FAST_ATTEMPTS + 1) { policy.tick(0.0, 0.0) }
        assertEquals(DirectPathSchedule.SLOW_INTERVAL, policy.interval, 0.0)
        assertEquals(relayAgain, policy.checkPath(0.0, 3.0).take(3))
    }

    @Test
    fun anAddressThatFailedValidationIsNotProbedAgainForAMinute() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.validated(PEER, 0.0)
        assertEquals(listOf(PathAction.Echo(LAN_MAC)), policy.tick(0.0, 0.0))
        assertEquals(listOf(PathAction.Probe(LAN_MAC)), policy.echoAnswered(LAN_MAC, 0.0))
        policy.failedValidation(LAN_MAC, 0.0)
        assertTrue(policy.echoAnswered(LAN_MAC, 5.0).isEmpty())
        assertFalse(PathAction.Echo(LAN_MAC) in policy.tick(59.0, 0.0))
        assertTrue(PathAction.Probe(LAN_MAC) in policy.tick(61.0, 0.0))
    }

    @Test
    fun aNewRelayRouteThatFailsToValidateRestsAndAsksForAnother() {
        val policy = dialer(startsOnRelay = false)
        assertEquals(listOf(PathAction.Probe(RELAY)), policy.tick(0.0, 0.0))
        assertEquals(listOf(PathAction.RenewRelay), policy.failedValidation(RELAY, 0.0))
        assertTrue(policy.tick(0.25, 0.0).isEmpty())
        assertEquals(listOf(PathAction.Probe(RELAY)), policy.tick(61.0, 0.0))
    }

    @Test
    fun aNewRelayRouteIsMovedOntoOnceItValidatesAndThenTheComputerIsAskedFor() {
        val policy = dialer(startsOnRelay = false)
        policy.tick(0.0, null)
        assertTrue(policy.isMovingToRelay(1.0))
        assertEquals(listOf(PathAction.Migrate(RELAY), PathAction.OnPath(PathKind.RELAY)), policy.validated(RELAY, 0.0))
        assertFalse(policy.isMovingToRelay(1.0))
        assertEquals(listOf(PathAction.AskRelay), policy.tick(0.0, null))
    }

    @Test
    fun aRelayStillSilentAfterTheFallBackIsGivenANewRouteOnce() {
        val policy = dialer()
        policy.validated(PEER, 0.0)
        policy.tick(0.0, 3.0)
        assertFalse(PathAction.RenewRelay in policy.tick(1.0, 4.0))
        assertTrue(PathAction.RenewRelay in policy.tick(4.0, 7.0))
        assertFalse(PathAction.RenewRelay in policy.tick(5.0, 8.0))
    }

    @Test
    fun aRelayThatAnswersAfterTheFallBackIsLeftAlone() {
        val policy = dialer()
        policy.validated(PEER, 0.0)
        policy.tick(0.0, 3.0)
        assertFalse(PathAction.RenewRelay in policy.tick(4.0, 0.2))
    }

    @Test
    fun theMoveBackFailingToValidateAsksForANewRouteOncePerCooldown() {
        val policy = dialer()
        policy.validated(PEER, 0.0)
        policy.tick(0.0, 3.0)
        assertEquals(listOf(PathAction.RenewRelay), policy.failedValidation(RELAY, 1.0))
        assertTrue(policy.failedValidation(RELAY, 2.0).isEmpty())
    }

    @Test
    fun aNetworkChangeAsksForANewRouteKeepsTheComputersAddressAndForgetsFailures() {
        val policy = dialer()
        policy.peerAddressAnswered(PEER)
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.validated(PEER, 0.0)
        policy.failedValidation(LAN_MAC, 0.0)
        assertEquals(listOf(PathAction.RenewRelay, PathAction.Report(DirectPathState.NotTried)), policy.networkChanged(1.0))
        assertNull(policy.direct)
        assertEquals(PEER, policy.lastKnownPeer)
        val next = policy.tick(2.0, null)
        assertTrue(PathAction.Knock(PEER) in next)
        assertTrue(PathAction.Echo(LAN_MAC) in next)
    }

    @Test
    fun aReplacementPolicyTriesTheAddressItsPredecessorLearnt() {
        val policy = dialer()
        policy.remember(PEER)
        assertTrue(PathAction.Knock(PEER) in policy.tick(0.0, null))
    }

    @Test
    fun theRelayRouteStaysWarmWhileDirectButNotOnTheLan() {
        val punched = dialer()
        punched.validated(PEER, 0.0)
        assertEquals(listOf(PathAction.RefreshRelayBinding), punched.tick(11.0, 0.0))

        val lan = dialer()
        lan.announcedAddresses(listOf(LAN_MAC))
        lan.validated(LAN_MAC, 0.0)
        assertTrue(lan.tick(11.0, 0.0).isEmpty())
    }

    @Test
    fun theVerdictComesOnce() {
        val policy = dialer()
        assertTrue(PathAction.VerdictDue in policy.tick(9.0, null))
        assertFalse(PathAction.VerdictDue in policy.tick(9.0, null))
    }

    @Test
    fun aWorkingLanAddressIsALanPathAndBeatsAPublicOneNotTheReverse() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.validated(PEER, 0.0)
        assertEquals(listOf(PathAction.Echo(LAN_MAC)), policy.tick(0.0, 0.0))
        assertEquals(PathAction.OnPath(PathKind.LAN), policy.validated(LAN_MAC, 0.0).last())
        assertTrue(policy.validated(PEER, 0.0).isEmpty())
        assertTrue(policy.tick(0.0, 0.0).isEmpty())
    }

    @Test
    fun ipv6ReplacesAPunchedMappingButNotTheLan() {
        val policy = dialer()
        policy.validated(PEER, 0.0)
        policy.announcedAddresses(listOf(MAC_IPV6))
        assertTrue(PathAction.Echo(MAC_IPV6) in policy.tick(0.0, 0.0))
        assertEquals(PathAction.OnPath(PathKind.IPV6), policy.validated(MAC_IPV6, 10.0).last())
        policy.announcedAddresses(listOf(LAN_MAC, MAC_IPV6))
        assertEquals(PathAction.Migrate(LAN_MAC), policy.validated(LAN_MAC, 10.0).first())
        assertTrue(policy.validated(MAC_IPV6, 20.0).isEmpty())
    }

    @Test
    fun aLeftAddressMustAnswerTheEchoAgainBeforeItIsProbed() {
        val policy = dialer()
        policy.announcedAddresses(listOf(LAN_MAC))
        policy.echoAnswered(LAN_MAC, 0.0)
        policy.validated(LAN_MAC, 0.0)
        policy.checkPath(0.0, 3.0)
        val next = policy.tick(0.0, 0.0)
        assertTrue(PathAction.Echo(LAN_MAC) in next)
        assertFalse(PathAction.Probe(LAN_MAC) in next)
    }

    @Test
    fun anAddressThatNeverAnswersIsNeverHandedToQuiche() {
        val policy = dialer()
        policy.peerAddressAnswered(PEER)
        for (second in listOf(1.0, 4.0, 10.0, 30.0)) {
            val actions = policy.tick(second, null)
            assertTrue(PathAction.Echo(PEER) in actions)
            assertFalse(PathAction.Probe(PEER) in actions)
        }
    }

    @Test
    fun whileTheRelayCannotSayWhereTheComputerIsItIsAskedEverySecondNotEveryThree() {
        val policy = dialer()
        assertEquals(3, (1..12).count { PathAction.AskRelay in policy.tick(0.0, null) })
        policy.peerAddressAnswered(PEER)
        assertEquals(1, (1..12).count { PathAction.AskRelay in policy.tick(0.0, null) })
    }

    @Test
    fun aRefusedProbeIsAskedAgainASecondLater() {
        val policy = dialer()
        policy.peerAddressAnswered(PEER)
        policy.echoAnswered(PEER, 0.0)
        policy.probeRefused(PEER, 0.0)
        assertFalse(PathAction.Probe(PEER) in policy.tick(0.5, null))
        assertTrue(PathAction.Probe(PEER) in policy.tick(1.1, null))
    }

    @Test
    fun aSecondAnswerFromAnAddressBeingValidatedStartsNothing() {
        val policy = dialer()
        policy.peerAddressAnswered(PEER)
        assertEquals(listOf(PathAction.Probe(PEER)), policy.echoAnswered(PEER, 0.0))
        assertTrue(policy.echoAnswered(PEER, 0.0).isEmpty())
    }

    @Test
    fun aNatNamingANewPortOnEveryAskRestartsTheFastRoundsOnce() {
        val policy = dialer()
        repeat(20) { policy.tick(0.0, null) }
        policy.peerAddressAnswered(PEER)
        assertEquals(DirectPathSchedule.FAST_INTERVAL, policy.interval, 0.0)
        repeat(20) { policy.tick(0.0, null) }
        policy.peerAddressAnswered(address("203.0.113.7:50123"))
        assertEquals(DirectPathSchedule.SLOW_INTERVAL, policy.interval, 0.0)
    }

    @Test
    fun anAddressAnnouncedAfterTheFastRoundsGetsFastRoundsOfItsOwn() {
        val policy = dialer()
        policy.peerAddressAnswered(PEER)
        repeat(DirectPathSchedule.FAST_ATTEMPTS + 1) { policy.tick(0.0, null) }
        policy.announcedAddresses(listOf(MAC_IPV6))
        assertEquals(DirectPathSchedule.FAST_INTERVAL, policy.interval, 0.0)
    }

    @Test
    fun anAnnouncementIsTrimmedToEightAddressesNeverLoopbackAndOneRouterForward() {
        val many = dialer()
        many.announcedAddresses(listOf(address("127.0.0.1:1"), address("fe80::1:1")) + (1..20).map { address("192.168.1.$it:50000") })
        assertEquals(8, many.tick(0.0, null).echoes().size)

        val forwards = dialer()
        forwards.announcedAddresses(listOf("198.51.100.9:4433", "198.51.100.10:4433", "203.0.113.5:80").map(::address))
        assertEquals(listOf(PathAction.Echo(address("198.51.100.9:4433"))), forwards.tick(0.0, null).echoes())
    }
}
