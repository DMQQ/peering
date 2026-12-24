package pl.dmq.peering.ui.wiring

import android.app.Application
import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class)
class PreferencesDevicePreferencesTest {
    private val stored = RuntimeEnvironment.getApplication().getSharedPreferences("prefs-test", Context.MODE_PRIVATE)

    private fun load() = PreferencesDevicePreferences(stored, "Pixel").prefs.value

    @Test
    fun dataFromBeforeTheSessionChoicesLoadsWithTheirDefaults() {
        stored.edit().putString("device_name", "Mine").commit()

        val prefs = load()

        assertEquals("Mine", prefs.deviceName)
        assertEquals(1.0, prefs.pointerSpeed, 0.0)
        assertEquals(true, prefs.suggestsActions)
        assertEquals(false, prefs.showsPing)
        assertEquals(false, prefs.showsVideoStats)
        assertEquals(false, prefs.hasSeenLandscapeHint)
    }

    @Test
    fun theSessionChoicesSurviveAReload() {
        PreferencesDevicePreferences(stored, "Pixel").update {
            it.copy(pointerSpeed = 2.5, suggestsActions = false, showsPing = true, showsVideoStats = true, hasSeenLandscapeHint = true)
        }

        val prefs = load()

        assertEquals(2.5, prefs.pointerSpeed, 0.0)
        assertEquals(false, prefs.suggestsActions)
        assertEquals(true, prefs.showsPing)
        assertEquals(true, prefs.showsVideoStats)
        assertEquals(true, prefs.hasSeenLandscapeHint)
    }

    @Test
    fun anUnofferedPointerSpeedFallsBack() {
        stored.edit().putFloat("pointer_speed", 40f).commit()

        assertEquals(1.0, load().pointerSpeed, 0.0)
    }
}
