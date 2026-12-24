package pl.dmq.peering.feature.sessionmode

import org.junit.Assert.assertTrue
import org.junit.Test

class TrackpadGesturesTest {
    @Test
    fun aSwipeOnAHostWithoutDesktopsSendsNothing() {
        TrackpadSwipe.entries.forEach { assertTrue(it.commands(null, desktops = false).isEmpty()) }
    }
}
