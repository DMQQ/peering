package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PendingLaunchesTest {
    private val start = 1_000_000L

    @Test
    fun `an app asked for is pending until it is on screen`() {
        val launches = PendingLaunches().begin("a", start)

        assertTrue(launches.isPending("a", null, nowMs = start + 1_000))
        assertFalse(launches.isPending("a", "a", nowMs = start + 1_000))
    }

    @Test
    fun `a new picture ends the wait before the catalogue names its app`() {
        val launches = PendingLaunches().begin("a", start, showing = "window:1")

        assertTrue(launches.isPending("a", null, "window:1", start + 1_000))
        assertFalse(launches.isPending("a", null, "app:9", start + 1_000))
    }

    @Test
    fun `an unanswered request stops counting after the timeout`() {
        val launches = PendingLaunches().begin("a", start)

        assertTrue(launches.hasPending(start + 7_999))
        assertFalse(launches.isPending("a", null, nowMs = start + 8_000))
        assertFalse(launches.hasPending(start + 8_000))
    }

    @Test
    fun `another app is not held by this one`() {
        assertFalse(PendingLaunches().begin("a", start).isPending("b", null, nowMs = start))
    }

    @Test
    fun `pruning drops only what has timed out`() {
        val launches = PendingLaunches().begin("old", start).begin("new", start + 7_000).prune(start + 9_000)

        assertFalse(launches.isPending("old", null, nowMs = start))
        assertTrue(launches.isPending("new", null, nowMs = start + 9_000))
    }

    @Test
    fun `an answer belongs to the latest ask and outlasts the wait`() {
        val launches = PendingLaunches().begin("a", start).begin("b", start + 1)
            .adopt("window:2", start + 2)
            .prune(start + 60_000)

        assertEquals("b", launches.bundleIdentifier("window:2"))
    }

    @Test
    fun `an answer with nothing waiting names no app`() {
        val launches = PendingLaunches().begin("a", start).adopt("window:2", start + 2)
            .adopt("window:2", start + 9_000)

        assertNull(launches.bundleIdentifier("window:2"))
    }
}
