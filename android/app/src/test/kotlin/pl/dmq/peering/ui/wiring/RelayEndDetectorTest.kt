package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RelayEndDetectorTest {
    @Test
    fun aRedialInTheMiddleOfARelayedSessionIsNotItsEnd() {
        val detector = RelayEndDetector()
        detector.endedWith(RelayStanding.InUse)

        assertFalse(detector.endedWith(RelayStanding.Redialling))
        assertFalse(detector.endedWith(RelayStanding.InUse))
    }

    @Test
    fun theSessionLeavingTheRelayAfterARedialEndsIt() {
        val detector = RelayEndDetector()
        detector.endedWith(RelayStanding.InUse)
        detector.endedWith(RelayStanding.Redialling)

        assertTrue(detector.endedWith(RelayStanding.NotInUse))
        assertFalse(detector.endedWith(RelayStanding.NotInUse))
    }

    @Test
    fun aSessionThatNeverUsedTheRelayNeverEndsOne() {
        assertFalse(RelayEndDetector().endedWith(RelayStanding.NotInUse))
    }
}
