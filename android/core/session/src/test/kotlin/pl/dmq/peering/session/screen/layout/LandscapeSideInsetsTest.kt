package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.screen.pointer.ScreenSize

class LandscapeSideInsetsTest {
    private fun insets(housingIsTrailing: Boolean) = LandscapeSideInsets.of(
        safeLeading = 62.0, safeTrailing = 62.0, housingIsTrailing = housingIsTrailing,
        railWidth = 54.0, gap = 8.0, edgeGap = 16.0,
    )

    @Test
    fun `the trailing rail moves to the edge when the housing is on the other side`() {
        val result = insets(housingIsTrailing = false)

        assertEquals(62.0, result.trailingRailOutset, 0.0)
        assertEquals(132.0, result.leading, 0.0)
        assertEquals(78.0, result.trailing, 0.0)
        assertEquals(16.0, result.trailingRailPadding, 0.0)
    }

    @Test
    fun `the trailing rail stays inside the safe area under the housing`() {
        val result = insets(housingIsTrailing = true)

        assertEquals(0.0, result.trailingRailOutset, 0.0)
        assertEquals(result.leading, result.trailing, 0.0)
    }

    @Test
    fun `a tall picture stays centred on the screen`() {
        val sides = insets(false).around(ScreenSize(900.0, 1600.0), ScreenSize(874.0, 402.0))

        assertEquals(132.0 to 132.0, sides)
    }

    @Test
    fun `a wide picture uses all the room between the rails`() {
        val sides = insets(false).around(ScreenSize(1600.0, 900.0), ScreenSize(874.0, 402.0))

        assertEquals(132.0 to 78.0, sides)
    }
}
