package pl.dmq.peering.feature.remote.dock

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PendingLaunchesTest {
    private val start = 1_000.0

    @Test
    fun anAppAskedForIsPendingUntilItIsOnScreen() {
        val launches = PendingLaunches().begin("a", start)

        assertTrue(launches.isPending("a", shownApplication = null, now = start + 1))
        assertFalse(launches.isPending("a", shownApplication = "a", now = start + 1))
    }

    @Test
    fun aRequestThatIsNeverAnsweredStopsCountingAfterTheTimeout() {
        val launches = PendingLaunches().begin("a", start)

        assertFalse(launches.isPending("a", null, start + PendingLaunches.TIMEOUT_SECONDS + 0.1))
    }

    @Test
    fun anotherAppIsNotHeldByThisOne() {
        assertFalse(PendingLaunches().begin("a", start).isPending("b", null, start))
    }

    @Test
    fun pruningDropsOnlyWhatHasTimedOut() {
        val pruned = PendingLaunches().begin("old", start).begin("new", start + 7).pruned(start + 9)

        assertFalse(pruned.isPending("old", null, start + 9))
        assertTrue(pruned.isPending("new", null, start + 9))
    }

    @Test
    fun whenEverythingHasTimedOutPruningLeavesNothingToWatch() {
        assertTrue(PendingLaunches().begin("a", start).pruned(start + 20).isEmpty)
    }
}
