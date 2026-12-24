package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.screen.shortcuts.SideKeys

class LandscapeSideInsetsTest {
    private fun insets(housingIsTrailing: Boolean) = LandscapeSideInsets(40.0, 40.0, housingIsTrailing, railWidth = 54.0, gap = 8.0, edgeGap = 16.0)

    @Test
    fun `the trailing rail leaves the housing's margin when the housing is on the other side`() {
        val away = insets(housingIsTrailing = false)

        assertEquals(110.0, away.leading, 0.0)
        assertEquals(78.0, away.trailing, 0.0)
        assertEquals(110.0, insets(housingIsTrailing = true).trailing, 0.0)
    }

    @Test
    fun `a narrow picture stays in the screen's middle`() {
        assertEquals(110.0 to 110.0, insets(false).around(400.0, 800.0, 900.0, 400.0))
        assertEquals(110.0 to 78.0, insets(false).around(1600.0, 900.0, 900.0, 400.0))
    }

    @Test
    fun `the side keys lead with the app's own and repeat no keystroke`() {
        assertEquals(SideKeys.Kind.PLAYS, SideKeys.kind("com.spotify.client"))
        assertEquals(SideKeys.Kind.EDITS, SideKeys.kind("com.jetbrains.intellij"))
        assertEquals(null, SideKeys.kind("com.example"))
        assertEquals(listOf("a", "c"), SideKeys.orbit("a", listOf("b", "c"), 2) { (if (it == "c") 2 else 1) to 0L })
    }
}
