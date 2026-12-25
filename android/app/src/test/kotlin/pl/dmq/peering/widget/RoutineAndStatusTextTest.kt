package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RoutineAndStatusTextTest {
    private fun routine(id: String, tone: RoutineTone = RoutineTone.SUCCEEDED, next: Long? = null, enabled: Boolean = true) =
        RoutineEntry(id, id, tone, next, enabled)

    @Test
    fun theRunningRoutineLeads() {
        val routines = listOf(routine("soon", next = 1), routine("now", RoutineTone.RUNNING))

        assertEquals("now", RoutineLead.of(routines)?.id)
    }

    @Test
    fun elseTheEnabledOneDueSoonestLeads() {
        val routines = listOf(routine("late", next = 9), routine("off", next = 1, enabled = false), routine("soon", next = 2))

        assertEquals("soon", RoutineLead.of(routines)?.id)
    }

    @Test
    fun elseTheFirstLeadsAndNoneMeansNoLead() {
        assertEquals("a", RoutineLead.of(listOf(routine("a"), routine("b")))?.id)
        assertNull(RoutineLead.of(emptyList()))
    }

    private val macs = listOf(KnownComputer("a", "Studio"), KnownComputer("b", "Laptop"), KnownComputer("c", "Mini"))

    @Test
    fun theStatusNamesTheFirstOpenMacAndHowManyMore() {
        val status = MacStatusText.of(QuickConnectSnapshot(macs, openIds = setOf("b", "c")))

        assertEquals(MacStatusText(isConnected = true, name = "Laptop", others = 1), status)
    }

    @Test
    fun withNothingOpenItNamesTheMacUsedLast() {
        assertEquals(MacStatusText(isConnected = false, name = "Studio", others = 0), MacStatusText.of(QuickConnectSnapshot(macs)))
        assertEquals(MacStatusText(isConnected = false, name = null, others = 0), MacStatusText.of(QuickConnectSnapshot()))
    }
}
