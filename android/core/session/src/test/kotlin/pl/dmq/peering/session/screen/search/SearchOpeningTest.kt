package pl.dmq.peering.session.screen.search

import org.junit.Test
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue

class SearchOpeningTest {
    @Test
    fun aWindowIsOpenOnceItsPictureIsShown() {
        val opening = SearchOpening.Source("window:2")
        assertFalse(opening.isOver("window:1", launchPending = false, elapsedMs = 1_000))
        assertTrue(opening.isOver("window:2", launchPending = false, elapsedMs = 1_000))
    }

    @Test
    fun aLaunchedAppIsOpenOnceTheLaunchIsNoLongerPending() {
        val opening = SearchOpening.Application("com.apple.Safari")
        assertFalse(opening.isOver(null, launchPending = true, elapsedMs = 3_000))
        assertTrue(opening.isOver(null, launchPending = false, elapsedMs = 3_000))
    }

    @Test
    fun theNoteNeitherFlashesByNorStaysForever() {
        val opening = SearchOpening.Source("window:2")
        assertFalse(opening.isOver("window:2", launchPending = false, elapsedMs = 200))
        assertTrue(opening.isOver("window:1", launchPending = true, elapsedMs = 8_000))
    }
}
