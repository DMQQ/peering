package pl.dmq.peering.session.agent.guard

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatFixture
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSpendingCap
import pl.dmq.peering.wire.AgentUsage
import pl.dmq.peering.wire.AgentUsageLimit

class AgentGuardTest {
    private fun usage(cost: Double? = null, used: Long? = null, window: Long? = null, limits: List<AgentUsageLimit> = emptyList()) =
        AgentUsage(used, window, inputTokens = 0, cachedTokens = 0, outputTokens = 0, costUSD = cost, limits = limits)

    @Test
    fun costAtOrPastTheCapIsAnOverrun() {
        val cap = AgentSpendingCap(costUSD = 2.0)
        assertNull(AgentSpendingGuard.overrun(cap, usage(cost = 1.99)))
        assertEquals(AgentSpendingGuard.Overrun.Cost(2.5, 2.0), AgentSpendingGuard.overrun(cap, usage(cost = 2.5)))
    }

    @Test
    fun contextPastItsPercentageIsAnOverrun() {
        val overrun = AgentSpendingGuard.overrun(AgentSpendingCap(contextPercent = 70), usage(used = 150_000, window = 200_000))
        assertEquals(AgentSpendingGuard.Overrun.Context(75, 70), overrun)
    }

    @Test
    fun aFigureTheCliNeverReportedHoldsNothing() {
        assertNull(AgentSpendingGuard.overrun(null, usage(cost = 100.0)))
        assertNull(AgentSpendingGuard.overrun(AgentSpendingCap(costUSD = 1.0, contextPercent = 10), usage()))
    }

    @Test
    fun typedCapsParseOnlyAsPositiveNumbersAndPercentages() {
        assertEquals(5.0, AgentSpendingGuard.parsedCost("$5", '.'))
        assertEquals(2.5, AgentSpendingGuard.parsedCost("2,5", ','))
        assertNull(AgentSpendingGuard.parsedCost("0", '.'))
        assertNull(AgentSpendingGuard.parsedCost("", '.'))
        assertNull(AgentSpendingGuard.parsedCost("Infinity", '.'))
        assertNull(AgentSpendingGuard.parsedCost("-5", '.'))
        assertNull(AgentSpendingGuard.parsedCost("1e9", '.'))
        assertNull(AgentSpendingGuard.parsedCost("12,34,5", '.'))
        assertEquals(80, AgentSpendingGuard.parsedPercent("80%"))
        assertNull(AgentSpendingGuard.parsedPercent("0"))
        assertNull(AgentSpendingGuard.parsedPercent("101"))
    }

    /** Read as 1, a chat stops at a dollar; read as nothing, it has no limit though one was typed. */
    @Test
    fun aThousandsSeparatorIsNotTheDecimalMark() {
        val expected = mapOf(
            ("1,000" to '.') to 1000.0, ("$1,000.50" to '.') to 1000.5, ("1.000" to ',') to 1000.0, ("1.000,50" to ',') to 1000.5,
            ("1 000" to ',') to 1000.0, ("1\u202F000" to ',') to 1000.0, ("1.000" to '.') to 1.0,
            ("2.5" to ',') to 2.5, ("2,5" to '.') to 2.5,
        )
        assertEquals(expected, expected.mapValues { (typed, _) -> AgentSpendingGuard.parsedCost(typed.first, typed.second) })
    }

    @Test
    fun aListingDropsGoneChatsCapsAndSendsThePreferenceAndTheRest() {
        val fixture = AgentChatFixture()
        fixture.guard.setCap("A", AgentSpendingCap(costUSD = 3.0))
        fixture.guard.setCap("gone", AgentSpendingCap(costUSD = 1.0))
        fixture.decisionsOnly = true
        fixture.sent.clear()

        fixture.chat.onEvent(AgentEvent.Snapshot(listOf(fixture.info)))

        assertEquals(
            listOf(AgentRequest.SetAlertPreference(true), AgentRequest.SetSpendingCap("A", AgentSpendingCap(costUSD = 3.0))),
            fixture.sent.filter { it !is AgentRequest.History },
        )
        assertEquals(setOf("A"), fixture.guard.caps.value.keys)
    }

    @Test
    fun capsSurviveARestartAndAnEmptyOneIsSentAsNone() {
        val fixture = AgentChatFixture()
        fixture.guard.setCap("A", AgentSpendingCap(contextPercent = 50))
        val again = AgentChatFixture(store = fixture.store)
        assertEquals(AgentSpendingCap(contextPercent = 50), again.guard.caps.value["A"])

        again.guard.setCap("A", AgentSpendingCap())
        assertEquals(AgentRequest.SetSpendingCap("A", null), again.sent.last())
        assertEquals(emptyMap<String, AgentSpendingCap>(), again.guard.caps.value)
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    @Test
    fun eachThresholdIsWarnedOncePerWindow() = runTest(UnconfinedTestDispatcher()) {
        val fixture = AgentChatFixture()
        val warnings = mutableListOf<AgentLimitWarning>()
        val job = launch { fixture.guard.warnings.toList(warnings) }
        fun report(fraction: Double, resetsAt: Double = 1000.0, label: String = "5 hours") = fixture.chat.onEvent(
            AgentEvent.UsageChanged("A", usage(limits = listOf(AgentUsageLimit(label, fraction, resetsAt)))),
        )

        report(0.79)
        report(0.82)
        report(0.85)
        report(0.96)
        report(0.99)
        report(0.99, label = "7 days")
        report(0.81, resetsAt = 19_000.0)
        job.cancel()

        assertEquals(listOf(80, 95, 80), warnings.map { it.percent })
    }
}
