package pl.dmq.peering.session.screen.dock

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class ApplicationUsageTest {
    private class MapStore : KeyValueStore {
        val values = mutableMapOf<String, String>()

        override fun read(key: String): String? = values[key]

        override fun write(key: String, value: String) {
            values[key] = value
        }
    }

    @Test
    fun usageIsCountedPerApp() {
        val usage = ApplicationUsage(MapStore(), "mac")
        usage.record("a")
        usage.record("a")
        usage.record("b")

        assertEquals(mapOf("a" to 2, "b" to 1), usage.counts)
    }

    @Test
    fun eachComputerKeepsItsOwnCounts() {
        val store = MapStore()
        ApplicationUsage(store, "one").record("a")

        assertEquals(emptyMap<String, Int>(), ApplicationUsage(store, "two").counts)
        assertEquals(mapOf("a" to 1), ApplicationUsage(store, "one").counts)
    }

    @Test
    fun aDamagedStoreReadsAsNothingUsed() {
        val store = MapStore().apply { values["application_usage.mac"] = "garbage\nb\tx\n\tx" }

        assertEquals(emptyMap<String, Int>(), ApplicationUsage(store, "mac").counts)
    }
}
