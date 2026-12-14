package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.feature.stage.ReconnectChecklist.Reached
import pl.dmq.peering.feature.stage.ReconnectTracker.Phase
import pl.dmq.peering.session.history.SessionRecord.Path

class ReconnectTrackerTest {
    private val tracker = ReconnectTracker()

    @Test
    fun aLivePictureOnAReadySessionHasNoStage() {
        assertNull(tracker.observe(Phase.READY, Path.LAN, 0, PictureState.LIVE).stage)
    }

    @Test
    fun aStalledPictureOnAReadySessionWaitsForTheMac() {
        assertEquals(ReconnectStage.WaitingForMac, tracker.observe(Phase.READY, Path.LAN, 0, PictureState.STALLED).stage)
    }

    @Test
    fun aRedialRemembersWhetherTheLastRouteWasTheRelay() {
        tracker.observe(Phase.READY, Path.RELAY, 0, PictureState.LIVE)
        assertEquals(ReconnectStage.Redialling(2, true), tracker.observe(Phase.RECONNECTING, null, 2, PictureState.STALLED).stage)
    }

    @Test
    fun aRedialStaysUpUntilItsPictureIsBack() {
        tracker.observe(Phase.RECONNECTING, null, 1, PictureState.STALLED)
        val ready = tracker.observe(Phase.READY, Path.LAN, 0, PictureState.WAITING)
        assertEquals(ReconnectStage.Redialling(1, false), ready.stage)
        assertEquals(Reached.READY, ready.reached)
        val back = tracker.observe(Phase.READY, Path.LAN, 0, PictureState.LIVE)
        assertNull(back.stage)
        assertEquals(Reached.RECOVERED, back.reached)
    }

    @Test
    fun aSessionThatEndsDuringARedialForgetsIt() {
        tracker.observe(Phase.RECONNECTING, null, 1, PictureState.STALLED)
        tracker.observe(Phase.OTHER, null, 0, PictureState.WAITING)
        assertNull(tracker.observe(Phase.READY, Path.LAN, 0, PictureState.WAITING).stage)
    }
}
