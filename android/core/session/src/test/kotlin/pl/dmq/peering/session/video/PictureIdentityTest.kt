package pl.dmq.peering.session.video

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.video.PictureIdentity.Change
import pl.dmq.peering.wire.CaptureCatalog
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.CaptureSourceDescriptor
import pl.dmq.peering.wire.CaptureSourceKind
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.VideoCodec
import pl.dmq.peering.wire.VideoStreamConfig

class PictureIdentityTest {
    private fun picture(sourceId: String?, width: Int, height: Int, movesOnItsOwn: Boolean = false) =
        PictureIdentity(sourceId, width.toDouble(), height.toDouble(), movesOnItsOwn)

    private fun config(width: Int, height: Int, sourceId: String = "display:1") =
        VideoStreamConfig(sourceId, VideoCodec.H264, width, height, emptyList())

    @Test
    fun theSameStreamDescribedAgainIsNotANewPicture() {
        assertEquals(Change.Unchanged, picture("display:1", 3024, 1964).change(to = picture("display:1", 3024, 1964)))
    }

    @Test
    fun aResizedWindowKeepsItsMagnification() {
        assertEquals(
            Change.Resized,
            picture("window:7", 580, 384, movesOnItsOwn = true).change(to = picture("window:7", 902, 640, movesOnItsOwn = true)),
        )
    }

    @Test
    fun aDisplayAtANewShapeIsNotThePictureTheZoomWasChosenFor() {
        assertEquals(Change.Replaced, picture("display:1", 3024, 1964).change(to = picture("display:1", 1920, 1080)))
    }

    @Test
    fun aSwitchBetweenTwoSourcesOfTheSameSizeIsStillASwitch() {
        assertEquals(Change.Replaced, picture("display:1", 2560, 1440).change(to = picture("display:2", 2560, 1440)))
    }

    @Test
    fun aPictureThatEarnsItsNameIsNotASourceChange() {
        assertEquals(
            Change.Unchanged,
            picture(null, 580, 384, movesOnItsOwn = true).change(to = picture("window:7", 580, 384, movesOnItsOwn = true)),
        )
    }

    @Test
    fun aDisplayEncodedAtAnotherSizeOfTheSameShapeKeepsTheZoom() {
        assertEquals(Change.Resized, picture("display:1", 3024, 1964).change(to = picture("display:1", 1512, 982)))
    }

    @Test
    fun aNamelessPictureAtAnotherSizeOfTheSameShapeStillResetsForADisplay() {
        assertEquals(Change.Replaced, picture(null, 3024, 1964).change(to = picture("display:1", 1512, 982)))
    }

    @Test
    fun aSourceWithNoCatalogueEntryIsOneWeCannotKnowIsFixed() {
        val display = CaptureSourceDescriptor(
            id = "display:1",
            kind = CaptureSourceKind.DISPLAY,
            title = "Built-in Display",
            source = CaptureSource.Display(1),
            pixelSize = PixelSize(3024.0, 1964.0),
        )
        val catalog = CaptureCatalog(displays = listOf(display))

        assertTrue(PictureIdentity.forStream(config(580, 384, "window:99"), catalog).contentMovesOnItsOwn)
        assertFalse(PictureIdentity.forStream(config(3024, 1964, display.id), catalog).contentMovesOnItsOwn)
    }

    @Test
    fun aMosaicIsKnownWithoutTheCatalogueAndNeverMovesOnItsOwn() {
        val mosaic = CaptureSource.Mosaic(MosaicLayout(PixelSize(1290.0, 1212.0), emptyList(), 15))

        val identity = PictureIdentity.forStream(config(1290, 1212, mosaic.stableId), catalog = null, source = mosaic)

        assertFalse(identity.contentMovesOnItsOwn)
        assertEquals(mosaic.stableId, identity.sourceId)
    }

    @Test
    fun theConfigsSourceWinsOverTheMostRecentRequest() {
        val mosaic = CaptureSource.Mosaic(MosaicLayout(PixelSize(1290.0, 1212.0), emptyList(), 15))

        val identity = PictureIdentity.forStream(config(1290, 1212, "mosaic:answer"), catalog = null, source = mosaic)

        assertEquals("mosaic:answer", identity.sourceId)
    }

    @Test
    fun displaysAndMosaicsHoldTheirSizeWhileApplicationsAndWindowsMove() {
        assertFalse(CaptureSource.Display(1).contentMovesOnItsOwn)
        assertTrue(CaptureSource.Application(1).contentMovesOnItsOwn)
        assertTrue(CaptureSource.Window(1).contentMovesOnItsOwn)
    }
}
