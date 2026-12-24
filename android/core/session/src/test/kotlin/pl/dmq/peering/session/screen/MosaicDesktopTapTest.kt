package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Test

class MosaicDesktopTapTest {
    @Test
    fun tappingTheCurrentDesktopOfAPickedScreenTakesItOut() {
        assertEquals(MosaicDesktopTap(switches = false, toggles = true), MosaicDesktopTap.of(picked = true, current = true))
    }

    @Test
    fun anotherDesktopOfAPickedScreenMovesTheTileWithoutAddingOne() {
        assertEquals(MosaicDesktopTap(switches = true, toggles = false), MosaicDesktopTap.of(picked = true, current = false))
    }

    @Test
    fun theCurrentDesktopOfAnUnpickedScreenAddsIt() {
        assertEquals(MosaicDesktopTap(switches = false, toggles = true), MosaicDesktopTap.of(picked = false, current = true))
    }

    @Test
    fun anotherDesktopOfAnUnpickedScreenSwitchesAndAddsIt() {
        assertEquals(MosaicDesktopTap(switches = true, toggles = true), MosaicDesktopTap.of(picked = false, current = false))
    }
}
