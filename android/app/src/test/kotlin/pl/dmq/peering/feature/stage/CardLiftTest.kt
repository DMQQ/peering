package pl.dmq.peering.feature.stage

import androidx.compose.ui.geometry.Rect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CardLiftTest {
    private val card = Rect(10f, 100f, 390f, 400f)
    private val screen = Rect(80f, 120f, 320f, 270f)
    private val lift = CardLift().apply { note("studio", card, screen) }

    @Test
    fun aConnectFromACardOpensOutOfItsBounds() {
        lift.open("studio", "Studio")
        assertEquals(card, lift.current?.card)
        assertEquals(screen, lift.current?.screen)
        assertFalse(lift.current?.returning ?: true)
    }

    @Test
    fun aComputerWithNoCardOnScreenOpensFromNowhere() {
        lift.open("mini", "Mini")
        assertNull(lift.current)
    }

    @Test
    fun givingUpGoesBackIntoTheSameCardEvenAfterItLanded() {
        lift.open("studio", "Studio")
        lift.done()
        lift.giveBack("studio")
        assertEquals(card, lift.current?.card)
        assertTrue(lift.current?.returning ?: false)
    }

    @Test
    fun onlyTheCardThatWasOpenedIsGivenBackAndOnlyOnce() {
        lift.open("studio", "Studio")
        lift.done()
        lift.giveBack("mini")
        assertNull(lift.current)
        lift.giveBack("studio")
        lift.done()
        lift.giveBack("studio")
        assertNull(lift.current)
    }
}
