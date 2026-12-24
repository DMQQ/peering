package pl.dmq.peering.session.screen.gesture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewSize

class PictureTouchTest {
    private val heard = mutableListOf<TouchGesture>()
    private val touch = PictureTouch { heard += it }

    private fun at(x: Double, y: Double) = ViewPoint(x, y)

    @Test
    fun aFingerDownAndUpInPlaceIsATap() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.up(1, at(104.0, 100.0), 200)
        assertEquals(listOf<TouchGesture>(TouchGesture.Tap(at(100.0, 100.0))), heard)
    }

    @Test
    fun aMovingFingerDragsThePointerFromWhereItStartedAndShowsTheStick() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.move(1, at(105.0, 100.0))
        assertTrue(heard.isEmpty())
        touch.move(1, at(120.0, 100.0))
        touch.move(1, at(120.0, 110.0))
        touch.up(1, at(120.0, 110.0), 900)
        assertEquals(
            listOf(
                TouchGesture.Stick(at(100.0, 100.0), at(120.0, 100.0)),
                TouchGesture.Drag(ViewSize(20.0, 0.0)),
                TouchGesture.Stick(at(100.0, 100.0), at(120.0, 110.0)),
                TouchGesture.Drag(ViewSize(0.0, 10.0)),
                TouchGesture.Stick(at(100.0, 100.0), null),
            ),
            heard,
        )
    }

    @Test
    fun aFingerHeldStillPressesAfterFourTenthsOfASecondAndReleasesOnLift() {
        touch.down(1, at(100.0, 100.0), 0)
        assertEquals(400L, touch.holdRemaining(0))
        assertTrue(touch.holdElapsed(400))
        touch.move(1, at(130.0, 100.0))
        touch.up(1, at(130.0, 100.0), 900)
        assertEquals(
            listOf(
                TouchGesture.HoldStart(at(100.0, 100.0)),
                TouchGesture.Stick(at(100.0, 100.0), at(130.0, 100.0)),
                TouchGesture.HoldMove(at(130.0, 100.0), ViewSize(30.0, 0.0)),
                TouchGesture.Stick(at(100.0, 100.0), null),
                TouchGesture.HoldEnd,
            ),
            heard,
        )
    }

    @Test
    fun cancellingReleasesAHeldButton() {
        touch.down(1, at(10.0, 10.0), 0)
        touch.holdElapsed(400)
        touch.cancel()
        assertEquals(TouchGesture.HoldEnd, heard.last())
    }

    @Test
    fun twoFingersTappedAreASecondaryClickAtTheFirst() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.down(2, at(160.0, 100.0), 20)
        touch.up(1, at(100.0, 100.0), 100)
        touch.up(2, at(160.0, 100.0), 110)
        assertEquals(listOf<TouchGesture>(TouchGesture.SecondaryTap(at(100.0, 100.0))), heard)
    }

    @Test
    fun twoFingersMovingTogetherDragAsAPair() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.down(2, at(160.0, 100.0), 10)
        touch.move(mapOf(1 to at(100.0, 130.0), 2 to at(160.0, 130.0)))
        touch.move(mapOf(1 to at(100.0, 140.0), 2 to at(160.0, 140.0)))
        touch.up(1, at(100.0, 140.0), 500)
        touch.up(2, at(160.0, 140.0), 500)
        assertEquals(TouchGesture.PairStart(at(130.0, 100.0)), heard.first())
        val travelled = heard.filterIsInstance<TouchGesture.PairDrag>().sumOf { it.delta.height }
        assertTrue("pair travel $travelled", travelled > 10.0)
        assertTrue(heard.none { it is TouchGesture.Pinch })
    }

    @Test
    fun spreadingFingersPinchesAndTheRestOfTheTouchNeverScrolls() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.down(2, at(200.0, 100.0), 10)
        touch.move(1, at(80.0, 100.0))
        touch.move(2, at(220.0, 100.0))
        touch.move(1, at(60.0, 100.0))
        touch.up(2, at(220.0, 100.0), 300)
        touch.move(1, at(60.0, 200.0))
        touch.up(1, at(60.0, 200.0), 400)
        assertTrue(heard.any { it is TouchGesture.Pinch && it.factor > 1 })
        assertEquals(TouchGesture.PinchEnd, heard.last())
        assertTrue(heard.none { it is TouchGesture.PairDrag || it is TouchGesture.Drag })
    }

    @Test
    fun threeFingersSwipeAndTakeTheTouchFromEverythingElse() {
        touch.down(1, at(100.0, 100.0), 0)
        touch.down(2, at(150.0, 100.0), 5)
        touch.down(3, at(200.0, 100.0), 9)
        for (id in 1..3) touch.move(id, at(50.0 + 50 * id - 80, 100.0))
        for (id in 1..3) touch.up(id, at(50.0 + 50 * id - 80, 100.0), 200)
        val swipe = heard.single() as TouchGesture.Swipe
        assertTrue(swipe.travel.width < -40)
    }

    @Test
    fun aHeldFingerInAnArrangementLiftsATileAndDropsIt() {
        touch.arranging = true
        touch.down(1, at(100.0, 100.0), 0)
        touch.move(1, at(111.0, 100.0))
        assertTrue(touch.holdElapsed(400))
        touch.move(1, at(200.0, 100.0))
        touch.up(1, at(200.0, 100.0), 900)
        assertEquals(
            listOf(TouchGesture.LiftStart(at(100.0, 100.0)), TouchGesture.LiftMove(at(200.0, 100.0)), TouchGesture.LiftEnd),
            heard,
        )
    }
}
