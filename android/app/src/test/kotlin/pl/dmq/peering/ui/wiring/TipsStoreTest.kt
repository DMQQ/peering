package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TipsStoreTest {
    private val preferences = FakePreferences()

    @Test
    fun aReadTourStaysReadUntilTheTipsAreAskedForAgain() {
        TipsStore(preferences).connectSeen()
        val later = TipsStore(preferences)
        assertFalse(later.connectDue)

        later.reset()

        assertTrue(TipsStore(preferences).connectDue)
    }
}
