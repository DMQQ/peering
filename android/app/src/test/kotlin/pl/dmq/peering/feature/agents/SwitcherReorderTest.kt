package pl.dmq.peering.feature.agents

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SwitcherReorderTest {
    /** Two columns of 100 by 100 cards in order a, b, c, d. */
    private val grid = mapOf(
        "a" to CellBounds(0f, 0f, 100f, 100f),
        "b" to CellBounds(100f, 0f, 200f, 100f),
        "c" to CellBounds(0f, 100f, 100f, 200f),
        "d" to CellBounds(100f, 100f, 200f, 200f),
    )
    private val ids = listOf("a", "b", "c", "d")

    @Test
    fun draggingForwardPutsTheCardAfterTheOneItIsOver() {
        assertEquals(listOf("b", "c", "a", "d"), SwitcherReorder().hover(ids, "a", 50f, 150f, grid))
    }

    @Test
    fun draggingBackwardPutsTheCardBeforeTheOneItIsOver() {
        assertEquals(listOf("d", "a", "b", "c"), SwitcherReorder().hover(ids, "d", 50f, 50f, grid))
    }

    @Test
    fun overItsOwnPlaceOrNoCardNothingMoves() {
        val reorder = SwitcherReorder()

        assertNull(reorder.hover(ids, "a", 50f, 50f, grid))
        assertNull(reorder.hover(ids, "a", 500f, 500f, grid))
    }

    @Test
    fun theCardJustSwappedWithIsIgnoredWhileItsBoundsAreStillTheOldOnes() {
        val reorder = SwitcherReorder()
        val moved = reorder.hover(ids, "a", 150f, 50f, grid)

        assertEquals(listOf("b", "a", "c", "d"), moved)
        assertNull(reorder.hover(moved!!, "a", 150f, 50f, grid))
    }

    @Test
    fun movingOverAnotherCardAllowsTheNextSwapAndTheOneBeforeItAgain() {
        val reorder = SwitcherReorder()
        val first = reorder.hover(ids, "a", 150f, 50f, grid)!!
        val second = reorder.hover(first, "a", 50f, 150f, grid)!!

        assertEquals(listOf("b", "c", "a", "d"), second)
        assertEquals(listOf("a", "b", "c", "d"), reorder.hover(second, "a", 150f, 50f, grid))
    }

    @Test
    fun aCardThatIsNoLongerOpenIsNotATarget() {
        assertNull(SwitcherReorder().hover(listOf("a", "c", "d"), "a", 150f, 50f, grid))
    }
}
