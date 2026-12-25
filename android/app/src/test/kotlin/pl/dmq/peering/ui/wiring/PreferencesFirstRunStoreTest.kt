package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PreferencesFirstRunStoreTest {
    private val preferences = FakePreferences()

    @Test
    fun aPutOffGuideStaysPutOffOnTheNextLaunch() {
        PreferencesFirstRunStore(preferences).dismissGuide()

        assertTrue(PreferencesFirstRunStore(preferences).isGuideDismissed())
    }

    @Test
    fun replayingTheTourOwesTheGuideAgain() {
        val store = PreferencesFirstRunStore(preferences)
        store.dismissGuide()

        store.reset()

        assertFalse(store.isGuideDismissed())
    }
}
