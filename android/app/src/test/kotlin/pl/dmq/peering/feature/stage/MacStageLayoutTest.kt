package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MacStageLayoutTest {
    @Test
    fun aTallScreenGivesTheMacMostOfItsWidth() {
        val width = MacStageLayout.displayWidthDp(400f, 900f)
        assertEquals(336f, width, 0.01f)
    }

    @Test
    fun aShortScreenShrinksTheMacToFitBetweenTheTextRooms() {
        val tall = MacStageLayout.displayWidthDp(400f, 900f)
        val short = MacStageLayout.displayWidthDp(400f, 520f)
        assertTrue(short < tall)
    }

    @Test
    fun noRoomLeftGivesNoSize() {
        assertEquals(0f, MacStageLayout.displayWidthDp(400f, 300f), 0f)
    }

    @Test
    fun aSidewaysPhoneSizesTheMacForTheLeftHalf() {
        assertEquals(396f, MacStageLayout.displayWidthDp(900f, 500f, compact = true), 0.1f)
        assertEquals(296.95f, MacStageLayout.displayWidthDp(900f, 300f, compact = true), 0.1f)
    }
}
