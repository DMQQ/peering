package pl.dmq.peering.session.hosts

import org.junit.Assert.assertEquals
import org.junit.Test

class MacListTest {
    @Test
    fun theOpenComputerThenReachableThenNewThenAway() {
        val list = MacList.ordered(listOf("away", "up", "open"), listOf("new", "up"), active = "open", reachable = setOf("up", "open"))
        assertEquals(listOf("open", "up", "new", "away"), list.map { it.hostId })
        assertEquals(listOf(true, true, false, true), list.map { it.isPaired })
    }

    @Test
    fun aPairedComputerNearbyIsListedOnce() {
        assertEquals(listOf("a"), MacList.ordered(listOf("a"), listOf("a"), null, setOf("a")).map { it.hostId })
    }

    @Test
    fun pairedComputersKeepTheirOrderWithinAGroup() {
        assertEquals(listOf("b", "a"), MacList.ordered(listOf("b", "a"), emptyList(), null, emptySet()).map { it.hostId })
    }
}
