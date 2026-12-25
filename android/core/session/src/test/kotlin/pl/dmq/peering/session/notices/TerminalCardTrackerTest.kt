package pl.dmq.peering.session.notices

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TerminalCardTrackerTest {
    private var now = 100L
    private val tracker = TerminalCardTracker { now }

    private fun shell(id: String, live: Boolean = true) = TerminalCardShell(id, "server-$id", live)

    @Test
    fun noShellsMeansNoCard() {
        assertNull(tracker.next(emptyList()))
    }

    @Test
    fun theNewestShellNamesTheCardAndTheOldestLiveOneTimesIt() {
        tracker.next(listOf(shell("a")))
        now = 500L

        val card = tracker.next(listOf(shell("a"), shell("b")))

        assertEquals(TerminalCard("server-b", startedAtMillis = 100L, shellCount = 2), card)
    }

    @Test
    fun aShellStillConnectingHasNoClock() {
        assertEquals(TerminalCard("server-a", startedAtMillis = null, shellCount = 1), tracker.next(listOf(shell("a", live = false))))
    }

    @Test
    fun aShellThatWentAwayTakesItsStartWithIt() {
        tracker.next(listOf(shell("a")))
        tracker.next(emptyList())
        now = 900L

        assertEquals(900L, tracker.next(listOf(shell("a")))?.startedAtMillis)
    }
}
