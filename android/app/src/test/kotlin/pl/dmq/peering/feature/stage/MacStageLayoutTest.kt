package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MacStageLayoutTest {
    @Test
    fun aTallScreenGivesTheMacMostOfItsWidth() {
        val width = MacStageLayout.displayWidthDp(400f, 900f, MacStageLayout.TEXT_TOP_DP, MacStageLayout.TEXT_BOTTOM_DP)
        assertEquals(336f, width, 0.01f)
    }

    @Test
    fun aShortScreenShrinksTheMacToFitBetweenTheTextRooms() {
        val tall = MacStageLayout.displayWidthDp(400f, 900f, MacStageLayout.TEXT_TOP_DP, MacStageLayout.TEXT_BOTTOM_DP)
        val short = MacStageLayout.displayWidthDp(400f, 520f, MacStageLayout.TEXT_TOP_DP, MacStageLayout.TEXT_BOTTOM_DP)
        assertTrue(short < tall)
    }

    @Test
    fun noRoomLeftGivesNoSize() {
        assertEquals(0f, MacStageLayout.displayWidthDp(400f, 300f, MacStageLayout.TEXT_TOP_DP, MacStageLayout.TEXT_BOTTOM_DP), 0f)
    }
}
