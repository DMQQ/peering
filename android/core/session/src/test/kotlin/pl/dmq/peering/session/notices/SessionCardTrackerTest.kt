package pl.dmq.peering.session.notices

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.controller.SessionFailure
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.terminal.TerminalTab
import pl.dmq.peering.wire.TerminalAttentionKind

class SessionCardTrackerTest {
    private var now = 1_000L
    private val tracker = SessionCardTracker { now }
    private val ready = SessionPhase.Ready("Studio", emptySet(), SessionRecord.Path.RELAY)
    private val failed = SessionPhase.Failed(SessionFailure.Quota, canRetry = false)

    private fun input(phase: SessionPhase, hostId: String = "h", sessions: Int = 1) =
        SessionCardInput(phase, hostId, "Studio", sessions, emptyList())

    @Test
    fun theClockStartsWhenTheSessionIsUpAndSurvivesAReconnect() {
        assertNull(tracker.next(input(SessionPhase.Connecting(SessionRecord.Path.LAN)), away = false)?.startedAtMillis)
        assertEquals(1_000L, tracker.next(input(ready), away = false)?.startedAtMillis)
        now = 5_000L
        val retrying = tracker.next(input(SessionPhase.Reconnecting(1)), away = false)

        assertEquals(SessionCard.Phase.Reconnecting, retrying?.phase)
        assertEquals(SessionRecord.Path.RELAY, retrying?.path)
        assertEquals(1_000L, retrying?.startedAtMillis)
    }

    @Test
    fun aSessionLostOnScreenIsDroppedAndOneLostInTheBackgroundIsPaused() {
        tracker.next(input(ready), away = false)
        assertEquals(SessionCard.Phase.Dropped, tracker.next(input(failed), away = false)?.phase)

        tracker.next(input(ready), away = false)
        assertEquals(SessionCard.Phase.Paused, tracker.next(input(SessionPhase.Ended), away = true)?.phase)
        assertEquals(SessionCard.Phase.Paused, tracker.next(input(SessionPhase.Ended), away = false)?.phase)
    }

    @Test
    fun onlyADeliberateEndTakesTheCardDown() {
        tracker.next(input(ready), away = false)

        assertNull(tracker.next(null, away = true))
        assertNull(tracker.next(input(SessionPhase.Idle), away = false))
    }

    @Test
    fun anotherMacStartsItsOwnClock() {
        tracker.next(input(ready), away = false)
        now = 9_000L

        assertEquals(9_000L, tracker.next(input(ready, hostId = "other"), away = false)?.startedAtMillis)
    }

    @Test
    fun workListsWhatWaitsOnYouFirstAndKeepsFour() {
        val tabs = listOf(
            TerminalTab("1", "build", true, 80, 24),
            TerminalTab("2", "gone", false, 80, 24),
            TerminalTab("3", "deploy", true, 80, 24, failure = "x"),
            TerminalTab("4", "ssh", true, 80, 24, attention = TerminalAttentionKind.PASSWORD),
            TerminalTab("5", "a", true, 80, 24),
            TerminalTab("6", "b", true, 80, 24),
        )

        val work = SessionWork.of(emptyList(), tabs)

        assertEquals(listOf("ssh", "build", "deploy", "a"), work.map { it.name })
        assertEquals(SessionCard.WorkState.Waiting, work.first().state)
        assertEquals(SessionCard.WorkState.Failed, work[2].state)
    }
}
