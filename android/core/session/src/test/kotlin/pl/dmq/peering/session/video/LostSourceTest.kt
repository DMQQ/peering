package pl.dmq.peering.session.video

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.SetCaptureSource

class LostSourceTest {
    private val window = descriptor(CaptureSource.Window(7), CaptureSourceKind.WINDOW)
    private val display = descriptor(CaptureSource.Display(1), CaptureSourceKind.DISPLAY)
    private val withWindow = CaptureCatalog(displays = listOf(display), windows = listOf(window))
    private val withoutWindow = CaptureCatalog(displays = listOf(display))

    private fun descriptor(source: CaptureSource, kind: CaptureSourceKind) =
        CaptureSourceDescriptor(source.stableId, kind, "", source = source, pixelSize = PixelSize(100.0, 100.0))

    private fun watching(): SourceSelection {
        val selection = SourceSelection()
        selection.onCatalog(withWindow)
        selection.choose(window.source)
        return selection
    }

    @Test
    fun aWindowThatLeftTheListIsNotLeftBeforeTheGraceHasPassed() {
        val selection = watching()

        assertNull(selection.onCatalog(withoutWindow))

        assertNull(selection.tick(10.0))
        assertNull(selection.tick(11.9))
        assertEquals(window.source, selection.chosen)
    }

    @Test
    fun aWindowStillMissingAfterTwoSecondsLeavesForTheFirstDisplay() {
        val selection = watching()
        selection.onCatalog(withoutWindow)
        selection.tick(10.0)

        assertEquals(SetCaptureSource(display.source), selection.tick(12.0))
        assertEquals(display.source, selection.chosen)
        assertNull(selection.tick(20.0))
    }

    @Test
    fun aWindowBackInTheNextCatalogueIsKept() {
        val selection = watching()
        selection.onCatalog(withoutWindow)
        selection.tick(10.0)
        selection.onCatalog(withWindow)

        assertNull(selection.tick(12.5))
        assertEquals(window.source, selection.chosen)
    }

    @Test
    fun aSteadyStreamOfCataloguesDoesNotHoldTheCheckOff() {
        val selection = watching()
        var now = 10.0
        selection.onCatalog(withoutWindow)
        selection.tick(now)
        repeat(3) {
            now += 0.5
            selection.onCatalog(withoutWindow)
            assertNull(selection.tick(now))
        }

        assertEquals(SetCaptureSource(display.source), selection.tick(12.0))
    }

    @Test
    fun aLostWindowWithNoDisplayToGoToClearsTheChoice() {
        val selection = watching()
        selection.onCatalog(CaptureCatalog())
        selection.tick(10.0)

        assertNull(selection.tick(12.0))
        assertNull(selection.chosen)
    }
}
