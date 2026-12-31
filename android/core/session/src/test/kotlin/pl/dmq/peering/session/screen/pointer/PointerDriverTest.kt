package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.MouseDown
import pl.dmq.peering.wire.MouseMove
import pl.dmq.peering.wire.MouseUp
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.RemoteCommand

class PointerDriverTest {
    private val sent = mutableListOf<RemoteCommand>()
    private var speed = 1.0
    private val driver = PointerDriver({ sent += it }, { ScreenSize(1000.0, 500.0) }, { speed })

    private fun buttons() = sent.filter { it is MouseDown || it is MouseUp }

    @Test
    fun movingSendsWhereThePointerIsNowNotHowFarItWent() {
        speed = 2.0
        driver.moveByShare(0.1, -0.1)
        assertEquals(MouseMove(NormalizedPoint(0.7, 0.3)), sent.single())
    }

    @Test
    fun aPadMoveIsMeasuredAgainstThePadsWidthOnBothAxes() {
        driver.movePad(ScreenSize(20.0, 20.0), ScreenSize(200.0, 100.0))
        assertEquals(0.5 + 0.14, driver.cursor.x, 1e-9)
        assertEquals(0.5 + 0.28, driver.cursor.y, 1e-9)
    }

    @Test
    fun theComputersReportCountsOnlyUntilThisPhonePlacesThePointer() {
        driver.adopt(NormalizedPoint(0.2, 0.2))
        assertEquals(NormalizedPoint(0.2, 0.2), driver.cursor)
        driver.moveByShare(0.1, 0.0)
        driver.adopt(NormalizedPoint(0.9, 0.9))
        assertEquals(0.3, driver.cursor.x, 1e-9)
    }

    @Test
    fun aClickWhileTheButtonIsLockedLetsItGoAndDoesNotClick() {
        driver.toggleDragLock()
        sent.clear()
        driver.click(MouseButton.LEFT)
        assertEquals(listOf<RemoteCommand>(MouseUp(MouseButton.LEFT)), buttons())
        assertFalse(driver.isDragLocked)
        assertEquals(0, driver.clicks)
    }

    @Test
    fun releasingEverythingLeavesNoButtonDown() {
        driver.beginHoldDrag(NormalizedPoint(0.4, 0.4))
        driver.stickButton(MouseButton.RIGHT, down = true)
        assertTrue(driver.isHolding)
        driver.releaseAll()
        assertEquals(2, sent.count { it is MouseDown })
        assertEquals(2, sent.count { it is MouseUp })
        assertFalse(driver.isHolding)
    }

    @Test
    fun aButtonReleaseThatWasNeverPressedSendsNothing() {
        driver.stickButton(MouseButton.LEFT, down = false)
        assertTrue(sent.isEmpty())
    }

    @Test
    fun `a click is felt once, and moving, scrolling or letting go of a locked button is not`() {
        var felt = 0
        driver.onClicked = { felt++ }

        driver.moveByShare(0.1, 0.0)
        driver.scroll(0.0, 20.0)
        driver.toggleDragLock()
        driver.click(MouseButton.LEFT)
        assertEquals(0, felt)

        driver.click(MouseButton.RIGHT)
        assertEquals(1, felt)
        driver.tapAt(NormalizedPoint(0.4, 0.4), MouseButton.LEFT)
        assertEquals(2, felt)
        driver.beginPadDrag()
        driver.endPadDrag()
        assertEquals(3, felt)
    }
}
