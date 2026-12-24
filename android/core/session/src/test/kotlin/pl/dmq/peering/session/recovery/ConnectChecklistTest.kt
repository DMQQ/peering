package pl.dmq.peering.session.recovery

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.recovery.ReconnectChecklist.State.Current
import pl.dmq.peering.session.recovery.ReconnectChecklist.State.Done
import pl.dmq.peering.session.recovery.ReconnectChecklist.State.Pending

class ConnectChecklistTest {
    private fun states(reached: Int) = ConnectChecklist(reached).rows.map { it.state }

    @Test
    fun theFirstStepIsUnderWayBeforeAnythingIsReached() {
        assertEquals(listOf(Current, Pending, Pending), states(0))
    }

    @Test
    fun finishedStepsAreTickedAndTheNextIsUnderWay() {
        assertEquals(listOf(Done, Done, Current), states(2))
    }

    @Test
    fun everyStepIsTickedOnceThePictureArrives() {
        assertEquals(listOf(Done, Done, Done), states(3))
    }
}
