package pl.dmq.peering.session.path

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.path.PathStanding.Blocker
import pl.dmq.peering.session.ports.PeerAddress

class PathStandingTest {
    private val standing = PathStanding()
    private val forward = PEER

    /** A question and its answer every quarter second from [from] for [seconds]. */
    private fun keepAnswering(address: PeerAddress, from: Double, seconds: Double) {
        for (step in 0..(seconds * 4).toInt()) {
            standing.asked(address, from + step * 0.25)
            standing.answered(address, 0.02, from + step * 0.25 + 0.02)
        }
    }

    private fun answersOnce(address: PeerAddress, now: Double) {
        standing.asked(address, now)
        standing.answered(address, 0.004, now)
    }

    private fun onForward(now: Double, inUse: Double? = null) = standing.blocker(forward, PathKind.FORWARD, inUse, now)

    private fun onLan(now: Double, inUse: Double? = null) = standing.blocker(LAN_MAC, PathKind.LAN, inUse, now)

    @Test
    fun withNothingGoneWrongOneAnswerIsEnough() {
        assertEquals(Blocker.UNANSWERED, onLan(0.0))
        standing.asked(LAN_MAC, 0.0)
        assertEquals(Blocker.UNANSWERED, onLan(0.0))
        standing.answered(LAN_MAC, 0.004, 0.004)
        assertNull(onLan(0.004, inUse = 0.11))
    }

    @Test
    fun anAddressWhoseAnswersTakeClearlyLongerThanThePathInUseIsHeldBack() {
        standing.answered(forward, 0.3, 0.0)
        assertEquals(Blocker.SLOWER, onForward(0.0, inUse = 0.1))
        assertNull(onForward(0.0, inUse = 0.17))
        assertNull(onForward(0.0, inUse = null))
        assertFalse(PathStanding.isClearlySlower(0.2, 0.1))
        assertTrue(PathStanding.isClearlySlower(0.201, 0.1))
    }

    @Test
    fun oneSlowAnswerAmongQuickOnesDoesNotHoldAnAddressBack() {
        listOf(0.02, 0.4, 0.025).forEachIndexed { step, roundTrip -> standing.answered(LAN_MAC, roundTrip, step * 0.25) }
        assertNull(onLan(1.0, inUse = 0.03))
    }

    @Test
    fun afterASilenceAnAddressIsMovedOntoOnlyOnceItHasAnsweredEveryQuestionForThreeSeconds() {
        standing.wentSilent(null, 0.0)
        keepAnswering(forward, 0.0, seconds = 2.75)
        assertEquals(Blocker.UNPROVEN, onForward(2.8))
        keepAnswering(forward, 3.0, seconds = 0.25)
        assertNull(onForward(3.3))
    }

    @Test
    fun theLanIsHeldToTheSameProofInsideTheHoldDown() {
        standing.wentSilent(null, 0.0)
        answersOnce(LAN_MAC, 0.004)
        assertEquals(Blocker.UNPROVEN, onLan(0.004))
    }

    @Test
    fun aQuestionLeftUnansweredForASecondEndsTheRunOfAnswers() {
        standing.wentSilent(null, 0.0)
        keepAnswering(forward, 0.0, seconds = 2.0)
        standing.asked(forward, 2.25)
        assertEquals(Blocker.UNPROVEN, onForward(3.3))
        keepAnswering(forward, 3.5, seconds = 2.5)
        assertEquals(Blocker.UNPROVEN, onForward(6.1))
        keepAnswering(forward, 6.25, seconds = 0.5)
        assertNull(onForward(6.8))
    }

    @Test
    fun onceTheHoldDownIsOverOneAnswerIsEnoughAgainForAnAddressThatNeverFailed() {
        standing.wentSilent(LAN_MAC, 0.0)
        answersOnce(forward, 11.0)
        assertNull(onForward(11.0))
    }

    @Test
    fun aPathThatWentSilentRestsThenHasToKeepAnsweringAndIsForgivenTwoMinutesAfterItsRest() {
        standing.wentSilent(LAN_MAC, 0.0)
        keepAnswering(LAN_MAC, 1.0, seconds = 8.0)
        assertEquals(Blocker.RESTING, onLan(9.5))

        standing.forget(LAN_MAC)
        answersOnce(LAN_MAC, 11.0)
        assertEquals(Blocker.UNPROVEN, onLan(11.0))
        keepAnswering(LAN_MAC, 11.25, seconds = 3.0)
        assertNull(onLan(14.3))

        standing.forget(LAN_MAC)
        answersOnce(LAN_MAC, 129.0)
        assertEquals(Blocker.UNPROVEN, onLan(129.0))
        standing.forget(LAN_MAC)
        answersOnce(LAN_MAC, 131.0)
        assertNull(onLan(131.0))
    }

    @Test
    fun eachTimeAPathGoesSilentAgainBeforeItIsForgivenItsRestDoublesUpToFourMinutes() {
        var now = 0.0
        for (seconds in listOf(10, 20, 40, 80, 160, 240, 240)) {
            standing.wentSilent(forward, now)
            assertEquals(Blocker.RESTING, standing.restriction(forward, PathKind.FORWARD, now + seconds - 1))
            assertEquals(Blocker.UNPROVEN, standing.restriction(forward, PathKind.FORWARD, now + seconds + 1))
            now += seconds + 100
        }
    }

    @Test
    fun aPathThatGoesSilentAgainAfterItWasForgivenStartsFromTheFirstRest() {
        standing.wentSilent(forward, 0.0)
        standing.wentSilent(forward, 131.0)
        assertEquals(Blocker.UNPROVEN, standing.restriction(forward, PathKind.FORWARD, 142.0))
    }

    @Test
    fun twoMovesOntoBetterDirectPathsAreKeptTenSecondsApartExceptOntoTheLan() {
        standing.movedOntoDirectPath(0.0)
        standing.answered(forward, null, 2.0)
        standing.answered(LAN_MAC, null, 2.0)
        assertEquals(Blocker.SETTLING, onForward(2.0))
        assertNull(onLan(2.0))
        assertNull(onForward(10.0))
    }

    @Test
    fun aNetworkChangeForgetsWhatWasAnsweredNotWhichPathFailedOrThatTheSessionIsHeld() {
        standing.wentSilent(LAN_MAC, 0.0)
        keepAnswering(forward, 0.0, seconds = 4.0)
        assertNull(onForward(4.1))
        standing.networkChanged()
        assertEquals(Blocker.UNPROVEN, onForward(4.1))
        assertEquals(Blocker.RESTING, standing.restriction(LAN_MAC, PathKind.LAN, 5.0))
    }
}
