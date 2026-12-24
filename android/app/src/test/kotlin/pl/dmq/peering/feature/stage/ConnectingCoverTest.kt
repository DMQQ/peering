package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.stage.ConnectingCover.Reached

class ConnectingCoverTest {
    @Test
    fun nothingIsReachedUntilTheSessionIsReady() {
        assertEquals(Reached.NOTHING, ConnectingCover.reached(sessionReady = false, pictureArrived = true))
    }

    @Test
    fun aReadySessionWithNoPictureWaitsForOne() {
        assertEquals(Reached.MAC, ConnectingCover.reached(sessionReady = true, pictureArrived = false))
        assertNull(ConnectingCover.finishDelayMs(Reached.MAC, elapsedMs = 60_000))
    }

    @Test
    fun theFinishWaitsOutTheFloorOnceThePictureIsHere() {
        assertEquals(1_000L, ConnectingCover.finishDelayMs(Reached.PICTURE, elapsedMs = 500))
        assertEquals(0L, ConnectingCover.finishDelayMs(Reached.PICTURE, elapsedMs = 4_000))
    }

    @Test
    fun theStepListFollowsTheConnectionAndCompletesOnlyOnTheFinish() {
        assertEquals(0, ConnectingCover.step(Reached.NOTHING, handshaking = false, finishing = false))
        assertEquals(1, ConnectingCover.step(Reached.NOTHING, handshaking = true, finishing = false))
        assertEquals(2, ConnectingCover.step(Reached.MAC, handshaking = false, finishing = false))
        assertEquals(2, ConnectingCover.step(Reached.PICTURE, handshaking = false, finishing = false))
        assertEquals(3, ConnectingCover.step(Reached.PICTURE, handshaking = false, finishing = true))
    }

    @Test
    fun anAttemptIsSlowFromTwelveSeconds() {
        assertFalse(ConnectingCover.isSlow(11_999))
        assertTrue(ConnectingCover.isSlow(12_000))
    }

    @Test
    fun theWayOutIsThereFromTheFirstSecondUntilTheConnectFinishesOrFails() {
        assertTrue(ConnectingCover.offersDisconnect(failed = false, finishing = false))
        assertFalse(ConnectingCover.offersDisconnect(failed = false, finishing = true))
        assertFalse(ConnectingCover.offersDisconnect(failed = true, finishing = false))
    }
}
