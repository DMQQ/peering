package pl.dmq.peering.session.hosts

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class OwedUnpairsTest {
    private class MapStore : KeyValueStore {
        val values = HashMap<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) { values[key] = value }
    }

    private val store = MapStore()
    private val owed = OwedUnpairs(store).apply {
        owe("mac-a", byteArrayOf(1))
        owe("mac-b", byteArrayOf(2))
    }
    private val now = 1_000_000.0

    @Test
    fun onlyAForgottenComputerOnThisNetworkIsDialled() {
        assertEquals(listOf("mac-b"), owed.due(setOf("mac-b", "never-paired"), emptySet(), emptyMap(), now))
    }

    @Test
    fun aComputerBeingToldIsNotDialledTwice() {
        assertEquals(listOf("mac-b"), owed.due(setOf("mac-a", "mac-b"), setOf("mac-a"), emptyMap(), now))
    }

    @Test
    fun aComputerJustTriedWaitsAMinute() {
        val tried = mapOf("mac-a" to now - 59, "mac-b" to now - 60)
        assertEquals(listOf("mac-b"), owed.due(setOf("mac-a", "mac-b"), emptySet(), tried, now))
    }

    @Test
    fun aDebtSurvivesARelaunchAndOneCanBePaidAlone() {
        owed.clear("mac-a")

        val relaunched = OwedUnpairs(store)
        assertNull(relaunched.keyOf("mac-a"))
        assertArrayEquals(byteArrayOf(2), relaunched.keyOf("mac-b"))
    }
}
