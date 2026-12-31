package pl.dmq.peering.feature.paywall

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.relay.PlanStanding

class RelayAllowanceTrackerTest {
    private class MemoryUsageStore(var stored: RelayUsageRecord = RelayUsageRecord()) : RelayUsageStore {
        override fun load(): RelayUsageRecord = stored

        override fun save(record: RelayUsageRecord) {
            stored = record
        }
    }

    private val windowStart = 1_760_227_200L
    private val noon = windowStart + 12 * 3600

    private fun tracker(
        scope: kotlinx.coroutines.CoroutineScope,
        store: RelayUsageStore = MemoryUsageStore(),
        clock: SettableClock = SettableClock(noon),
        plan: MutableStateFlow<PlanStanding> = MutableStateFlow(PlanStanding.NONE),
    ) = RelayAllowanceTracker(store, clock, plan, scope)

    @Test
    fun aFinishedRelayedStretchComesOffTheFreeTime() = runTest {
        val clock = SettableClock(noon)
        val tracker = tracker(backgroundScope, clock = clock)
        tracker.relayChanged(true)
        clock.unixTime = noon + 600
        tracker.relayChanged(false)

        assertEquals(600L, tracker.allowance.value.usedSeconds)
        assertEquals(1200L, tracker.allowance.value.remainingSeconds)
    }

    @Test
    fun aStretchThatEndsAfterTheRelaysCountKeepsComingOffItsFigure() = runTest {
        val clock = SettableClock(noon)
        val tracker = tracker(backgroundScope, clock = clock)
        tracker.relayReportedRemaining(1000)
        tracker.relayChanged(true)
        clock.unixTime = noon + 600
        tracker.relayChanged(false)

        assertEquals(400L, tracker.allowance.value.remainingSeconds)
    }

    @Test
    fun relayCountsAndStretchesArrivingFromManyThreadsAreAllKept() = runTest {
        val clock = SettableClock(noon)
        val store = MemoryUsageStore()
        val tracker = tracker(backgroundScope, store = store, clock = clock)
        val threads = (1..8).map { index ->
            Thread {
                repeat(50) {
                    tracker.relayReportedRemaining(1000L + index)
                    tracker.relayChanged(true)
                    tracker.relayChanged(false)
                }
            }
        }
        threads.forEach(Thread::start)
        threads.forEach(Thread::join)

        assertTrue(store.stored.report != null)
        assertEquals(store.stored, tracker.currentRecord())
    }

    @Test
    fun aLiveStretchShowsInTheFigureBeforeItEnds() = runTest {
        val clock = SettableClock(noon)
        val tracker = tracker(backgroundScope, clock = clock)
        tracker.relayChanged(true)
        clock.unixTime = noon + 90
        tracker.refresh()

        assertEquals(90L, tracker.allowance.value.usedSeconds)
    }

    @Test
    fun theRelaysCountOfTheTimeLeftReplacesTheLocalSum() = runTest {
        val clock = SettableClock(noon)
        val tracker = tracker(backgroundScope, clock = clock)
        tracker.relayChanged(true)
        clock.unixTime = noon + 600
        tracker.relayChanged(false)
        tracker.relayReportedRemaining(1703)

        assertEquals(1703L, tracker.allowance.value.remainingSeconds)
    }

    @Test
    fun theWindowTurnsOverWithTheRelaysDayWithoutAnyNewRecord() = runTest {
        val clock = SettableClock(noon)
        val tracker = tracker(backgroundScope, clock = clock)
        tracker.relayRefusedQuota()
        assertTrue(tracker.allowance.value.isSpent)

        clock.unixTime = windowStart + 24 * 3600 + 5
        tracker.refresh()
        assertEquals(0L, tracker.allowance.value.usedSeconds)
        assertFalse(tracker.allowance.value.isSpent)
    }

    @Test
    fun theRecordSurvivesARelaunch() = runTest {
        val store = MemoryUsageStore()
        val clock = SettableClock(noon)
        val first = tracker(backgroundScope, store = store, clock = clock)
        first.relayChanged(true)
        clock.unixTime = noon + 120
        first.relayChanged(false)

        assertEquals(120L, tracker(backgroundScope, store = store, clock = clock).allowance.value.usedSeconds)
    }

    @Test
    fun aRefusedQuotaSpendsTheWindowUntilAPurchaseLiftsTheLimit() = runTest {
        val plan = MutableStateFlow(PlanStanding.NONE)
        val tracker = tracker(backgroundScope, plan = plan)
        tracker.relayRefusedQuota()
        assertTrue(tracker.allowance.value.isSpent)

        plan.value = PlanStanding.PAID
        runCurrent()
        assertFalse(tracker.allowance.value.isSpent)
        assertFalse(tracker.allowance.value.isMetered)
    }

    /** A meter drawn while the store loads would flash at a subscriber, and the relay's zero would read as spent. */
    @Test
    fun nothingIsCountedDownUntilTheStoreAnswersAndTheRelaysCountIsKeptForThen() = runTest {
        val plan = MutableStateFlow(PlanStanding.UNKNOWN)
        val tracker = tracker(backgroundScope, plan = plan)
        tracker.relayRefusedQuota()
        assertFalse(tracker.allowance.value.isMetered)
        assertFalse(tracker.allowance.value.isSpent)

        plan.value = PlanStanding.NONE
        runCurrent()
        assertTrue(tracker.allowance.value.isSpent)
    }
}
