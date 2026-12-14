package pl.dmq.peering.session.relay

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RelayAllowanceTest {
    private val noon = 20_000 * 86_400.0 + 12 * 3_600

    private fun remaining(
        report: RelayRemainingReport?,
        spans: List<RelaySpan>,
        now: Double,
        allowance: Double? = 1_800.0,
        finished: List<RelaySpan> = emptyList(),
    ) = RelayAllowance.secondsRemaining(allowance, report, finished, spans, now)

    @Test
    fun aReportReadAtThisVeryMomentIsShownAsItWas() {
        val report = RelayRemainingReport(900.0, noon)

        assertEquals(900.0, remaining(report, listOf(RelaySpan(noon - 60, noon)), noon)!!, 0.0)
    }

    @Test
    fun aClockThatRanBackwardsNeverRaisesTheReport() {
        assertEquals(900.0, remaining(RelayRemainingReport(900.0, noon), emptyList(), noon - 10)!!, 0.0)
    }

    @Test
    fun relayTimeBeforeTheReportIsNotTakenOffAgain() {
        val before = RelaySpan(noon - 600, noon - 300)

        assertEquals(900.0, remaining(RelayRemainingReport(900.0, noon), listOf(before), noon + 120)!!, 0.0)
    }

    @Test
    fun onlyTheShareOfASpanAfterTheReportIsTakenOff() {
        val straddling = RelaySpan(noon - 100, noon + 60)

        assertEquals(840.0, remaining(RelayRemainingReport(900.0, noon), listOf(straddling), noon + 120)!!, 0.0)
    }

    @Test
    fun aReportOfNothingLeftStaysAtNothing() {
        assertEquals(0.0, remaining(RelayRemainingReport(0.0, noon), listOf(RelaySpan(noon, noon + 60)), noon + 60)!!, 0.0)
    }

    @Test
    fun spendingMoreThanTheReportLeavesZeroNotANegative() {
        assertEquals(0.0, remaining(RelayRemainingReport(30.0, noon), listOf(RelaySpan(noon, noon + 300)), noon + 300)!!, 0.0)
    }

    @Test
    fun aReportFromYesterdayLeavesThePhonesOwnSumToAnswer() {
        val finished = listOf(RelaySpan(noon - 900, noon - 300))

        assertEquals(1_200.0, remaining(RelayRemainingReport(10.0, noon - 86_400), emptyList(), noon, finished = finished)!!, 0.0)
    }

    @Test
    fun withoutAReportThePhonesOwnSumOfFinishedAndLiveSessionsAnswers() {
        val finished = listOf(RelaySpan(noon - 900, noon - 300))
        val live = listOf(RelaySpan(noon - 100, noon))

        assertEquals(1_100.0, remaining(null, live, noon, finished = finished)!!, 0.0)
    }

    @Test
    fun theOwnSumCountsOnlyTimeInsideTheWindow() {
        val straddlingMidnight = RelaySpan(RelayAllowance.windowStart(20_000.0) - 600, RelayAllowance.windowStart(20_000.0) + 300)

        assertEquals(1_500.0, remaining(null, emptyList(), noon, finished = listOf(straddlingMidnight))!!, 0.0)
    }

    @Test
    fun aPositiveRelayNumberBeatsAnEstimateThatSaysZero() {
        val spentByOurOwnSum = listOf(RelaySpan(noon - 7_200, noon - 600))
        val report = RelayRemainingReport(300.0, noon)

        assertEquals(260.0, remaining(report, listOf(RelaySpan(noon, noon + 40)), noon + 40, finished = spentByOurOwnSum)!!, 0.0)
    }

    @Test
    fun aPositiveReportThatRanDownIsFlooredAtZeroNotNegative() {
        assertEquals(0.0, remaining(RelayRemainingReport(100.0, noon), listOf(RelaySpan(noon, noon + 500)), noon + 500)!!, 0.0)
    }

    @Test
    fun anUnmeteredPlanHasNothingRemaining() {
        assertNull(remaining(RelayRemainingReport(900.0, noon), emptyList(), noon, allowance = null))
    }

    @Test
    fun theWindowTurnsOverAtTheRelaysOwnDayBoundary() {
        assertEquals(20_000.0, RelayAllowance.windowNumber(20_000 * 86_400.0), 0.0)
        assertEquals(19_999.0, RelayAllowance.windowNumber(20_000 * 86_400.0 - 1), 0.0)
    }

    private fun ask(metered: Boolean = true, identity: Boolean = true, host: String? = "A1B2C3", live: Boolean = false, last: Double? = null) =
        RelayRemainingAskPolicy.shouldAsk(metered, identity, host, live, last, nowSeconds = 1_000_000.0)

    @Test
    fun itAsksTheFirstTime() = assertTrue(ask())

    @Test
    fun itDoesNotAskAgainWithinSixtySecondsAndDoesAfter() {
        assertFalse(ask(last = 1_000_000.0 - 59))
        assertTrue(ask(last = 1_000_000.0 - 60))
    }

    @Test
    fun itNeverAsksForAnUnmeteredPlanWithoutAnIdentityOrAHostOrDuringARelayedSession() {
        assertFalse(ask(metered = false))
        assertFalse(ask(identity = false))
        assertFalse(ask(host = null))
        assertFalse(ask(live = true))
    }

    @Test
    fun theHostMostRecentlyConnectedToIsTheOneAskedAbout() {
        val last = mapOf("a" to noon, "b" to noon + 500, "c" to noon + 100)

        assertEquals("b", RelayRemainingAskPolicy.hostToAsk(listOf("a", "b", "c"), last))
        assertEquals("once", RelayRemainingAskPolicy.hostToAsk(listOf("never", "once"), mapOf("once" to noon)))
        assertEquals("C", RelayRemainingAskPolicy.hostToAsk(listOf("C"), emptyMap()))
        assertNull(RelayRemainingAskPolicy.hostToAsk(emptyList(), last))
    }
}
