package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.screen.tour.ScreenHints

class TipsStoreTest {
    private val preferences = FakePreferences()
    private val hints = ScreenHints(
        object : KeyValueStore {
            private val values = mutableMapOf<String, String>()
            override fun read(key: String): String? = values[key]
            override fun write(key: String, value: String) { values[key] = value }
        },
    )

    @Test
    fun aReadTourStaysReadUntilTheTipsAreAskedForAgain() {
        TipsStore(preferences, hints).connectSeen()
        val later = TipsStore(preferences, hints)
        assertFalse(later.connectDue)

        later.reset()

        assertTrue(TipsStore(preferences, hints).connectDue)
    }

    @Test
    fun askingForTheTipsAgainOwesTheSessionScreenTourTooButNotTheSidewaysHint() {
        hints.sawTour = true
        hints.sawLandscapeHint = true

        TipsStore(preferences, hints).reset()

        assertFalse(hints.sawTour)
        assertTrue(hints.sawLandscapeHint)
    }
}
