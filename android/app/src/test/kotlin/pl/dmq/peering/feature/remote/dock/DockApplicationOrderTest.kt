package pl.dmq.peering.feature.remote.dock

import org.junit.Assert.assertEquals
import org.junit.Test

class DockApplicationOrderTest {
    private fun rows(dock: List<String>, running: List<String>, installed: List<String>, runningBundles: Set<String> = emptySet()) =
        DockApplicationOrder.rows(dock, running, installed, runningBundles) { it }

    private fun picks(rows: List<DockApplicationRow<String>>, usage: Map<String, Int>, limit: Int) =
        DockApplicationOrder.picks(rows, usage, limit) { it }

    @Test
    fun pinnedAppsLeadInTheDocksOrderAndRunningOnesFollow() {
        val rows = rows(dock = listOf("b", "a", "gone"), running = listOf("a", "c"), installed = listOf("b", "d"))

        assertEquals(listOf("b", "a", "c"), rows.map { it.app })
        assertEquals(listOf(false, true, true), rows.map { it.isRunning })
    }

    @Test
    fun aHostWithoutADockStillShowsWhatIsRunning() {
        val rows = rows(dock = emptyList(), running = listOf("a", "c"), installed = listOf("b"))

        assertEquals(listOf("a", "c"), rows.map { it.app })
    }

    @Test
    fun anAppOpenWithoutAWindowStillCountsAsRunning() {
        val rows = rows(dock = listOf("b"), running = listOf("a"), installed = listOf("b", "c", "d"), runningBundles = setOf("b", "c"))

        assertEquals(listOf("b", "a", "c"), rows.map { it.app })
        assertEquals(listOf(true, true, true), rows.map { it.isRunning })
    }

    @Test
    fun theRowIsOpenAppsFirstThenTheMostUsedUpToTheLimit() {
        val all = listOf("a", "b", "c", "d", "e")
        val rows = rows(dock = all, running = listOf("x"), installed = all, runningBundles = setOf("c"))

        assertEquals(listOf("c", "x", "e", "b"), picks(rows, mapOf("e" to 9, "b" to 4), limit = 4).map { it.app })
    }

    @Test
    fun withNoUsageTheDocksOrderDecidesWhatFills() {
        val rows = rows(dock = listOf("a", "b", "c"), running = emptyList(), installed = listOf("a", "b", "c"))

        assertEquals(listOf("a", "b"), picks(rows, emptyMap(), limit = 2).map { it.app })
    }

    @Test
    fun aLimitBelowOneLeavesNothingAndARowThatFitsIsReturnedWhole() {
        val rows = rows(dock = listOf("a", "b"), running = emptyList(), installed = listOf("a", "b"))

        assertEquals(emptyList<String>(), picks(rows, emptyMap(), limit = 0).map { it.app })
        assertEquals(listOf("a", "b"), picks(rows, emptyMap(), limit = 9).map { it.app })
    }
}
