package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DockCatalogTest {
    private fun descriptor(source: CaptureSource, kind: CaptureSourceKind) =
        CaptureSourceDescriptor(source.stableId, kind, "", source = source, pixelSize = PixelSize(100.0, 100.0))

    private val catalog = CaptureCatalog(
        displays = listOf(descriptor(CaptureSource.Display(1), CaptureSourceKind.DISPLAY)),
        applications = listOf(descriptor(CaptureSource.Application(42), CaptureSourceKind.APPLICATION)),
        windows = listOf(descriptor(CaptureSource.Window(7), CaptureSourceKind.WINDOW)),
    )

    @Test
    fun aCatalogueFromAHostWithoutTheDockFieldsDecodesWithNone() {
        val old = CaptureCatalog.parse("""{"displays":[],"applications":[],"windows":[],"installedApplications":[]}""")
        assertNull(old.dockBundleIdentifiers)
        assertNull(old.runningBundleIdentifiers)
    }

    @Test
    fun theDockAndTheRunningAppsSurviveARoundTrip() {
        val sent = CaptureCatalog(
            dockBundleIdentifiers = listOf("com.apple.Safari", "com.apple.Notes"),
            runningBundleIdentifiers = listOf("com.apple.Finder"),
        )
        val back = CaptureCatalog.parse(sent.toJson())
        assertEquals(listOf("com.apple.Safari", "com.apple.Notes"), back.dockBundleIdentifiers)
        assertEquals(listOf("com.apple.Finder"), back.runningBundleIdentifiers)
    }

    @Test
    fun aWindowOrAppStillListedIsNotLost() {
        assertFalse(catalog.hasLost(CaptureSource.Window(7).stableId))
        assertFalse(catalog.hasLost(CaptureSource.Application(42).stableId))
    }

    @Test
    fun aWindowClosedOrAnAppQuitIsLost() {
        assertTrue(catalog.hasLost(CaptureSource.Window(8).stableId))
        assertTrue(catalog.hasLost(CaptureSource.Application(43).stableId))
    }

    @Test
    fun aDisplayOrAnArrangementMissingFromTheListIsLeftToItsOwnHandling() {
        assertFalse(catalog.hasLost(CaptureSource.Display(2).stableId))
        assertFalse(catalog.hasLost("mosaic:abc"))
    }
}
