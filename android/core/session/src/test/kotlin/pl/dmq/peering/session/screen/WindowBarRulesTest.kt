package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.PixelSize

class WindowBarRulesTest {
    private fun source(source: CaptureSource, title: String, bundle: String, subtitle: String? = null) = CaptureSourceDescriptor(
        id = source.stableId,
        kind = CaptureSourceKind.WINDOW,
        title = title,
        subtitle = subtitle,
        bundleIdentifier = bundle,
        source = source,
        pixelSize = PixelSize(10.0, 10.0),
    )

    private val app = CaptureSource.Application(7)
    private val first = source(CaptureSource.Window(1), "Inbox", "mail", subtitle = "Mail")
    private val second = source(CaptureSource.Window(2), "Draft", "mail", subtitle = "Mail")

    private fun catalog(vararg windows: CaptureSourceDescriptor) =
        CaptureCatalog(applications = listOf(source(app, "Mail app", "mail")), windows = windows.toList())

    @Test
    fun aCastWindowIsNamedByItsAppAndCanBeClosed() {
        assertEquals(CastSource("Mail", 2), WindowBarRules.cast(second.source, second.source.stableId, catalog(first, second)))
    }

    @Test
    fun aCastAppCanBeClosedOnlyWhenItHasOneWindow() {
        assertEquals(CastSource("Mail app", 1), WindowBarRules.cast(app, app.stableId, catalog(first)))
        assertEquals(CastSource("Mail app", null), WindowBarRules.cast(app, app.stableId, catalog(first, second)))
    }

    @Test
    fun nothingStandsForADisplayOrAPictureStillOnItsWay() {
        assertNull(WindowBarRules.cast(CaptureSource.Display(1), "display:1", catalog(first)))
        assertNull(WindowBarRules.cast(first.source, "display:1", catalog(first)))
        assertNull(WindowBarRules.cast(null, null, catalog(first)))
    }

    private val canvas = ViewSize(400.0, 800.0)

    private fun place(rect: ViewRect, zoom: Double = 1.0) = WindowBarRules.place(rect, canvas, zoom, safeTop = 30.0)

    @Test
    fun itSitsJustAboveTheWindowsTopLeftCorner() {
        assertEquals(WindowBarSpot(left = 20.0, top = 154.0, nameWidth = 292.0), place(ViewRect(20.0, 200.0, 360.0, 200.0)))
    }

    @Test
    fun itIsHeldUnderTheStatusBarAndOnTheScreen() {
        assertEquals(WindowBarSpot(left = 8.0, top = 32.0, nameWidth = 304.0), place(ViewRect(0.0, 40.0, 400.0, 500.0)))
        assertEquals(280.0, place(ViewRect(390.0, 200.0, 360.0, 200.0))!!.left, 0.0)
    }

    @Test
    fun itHidesWhileZoomedOrWhenTheWindowIsOffTheScreen() {
        assertNull(place(ViewRect(20.0, 200.0, 360.0, 200.0), zoom = 1.02))
        assertNull(place(ViewRect(20.0, -200.0, 360.0, 260.0)))
        assertNull(place(ViewRect(20.0, 740.0, 360.0, 200.0)))
    }
}
