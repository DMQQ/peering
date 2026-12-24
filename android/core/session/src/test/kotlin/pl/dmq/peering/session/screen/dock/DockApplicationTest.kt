package pl.dmq.peering.session.screen.dock

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class DockApplicationTest {
    private fun rows(
        dock: List<String>,
        running: List<String> = emptyList(),
        installed: List<String> = emptyList(),
        runningBundles: Set<String> = emptySet(),
    ) = DockApplicationOrder.rows(dock, running, installed, runningBundles) { it }

    private val store = object : KeyValueStore {
        private val values = mutableMapOf<String, String>()

        override fun read(key: String): String? = values[key]

        override fun write(key: String, value: String) {
            values[key] = value
        }
    }

    @Test
    fun `pinned apps lead in the Dock's order and running ones follow`() {
        val rows = rows(dock = listOf("b", "a", "gone"), running = listOf("a", "c"), installed = listOf("b", "d"))
        assertEquals(listOf("b", "a", "c"), rows.map { it.app })
        assertEquals(listOf(false, true, true), rows.map { it.isRunning })
    }

    @Test
    fun `a host without a Dock still shows what is running`() {
        val rows = rows(dock = emptyList(), running = listOf("a", "c"), installed = listOf("b"))
        assertEquals(listOf("a", "c"), rows.map { it.app })
    }

    @Test
    fun `an app open without a window still counts as running`() {
        val rows = rows(listOf("b"), listOf("a"), listOf("b", "c", "d"), setOf("b", "c"))
        assertEquals(listOf("b", "a", "c"), rows.map { it.app })
        assertEquals(listOf(true, true, true), rows.map { it.isRunning })
    }

    @Test
    fun `the row is open apps first then the most used up to the limit`() {
        val apps = listOf("a", "b", "c", "d", "e")
        val rows = rows(apps, listOf("x"), apps, setOf("c"))
        val picked = DockApplicationOrder.picks(rows, mapOf("e" to 9, "b" to 4), 4) { it }
        assertEquals(listOf("c", "x", "e", "b"), picked.map { it.app })
    }

    @Test
    fun `with no usage the Dock's order decides what fills`() {
        val apps = listOf("a", "b", "c")
        val picked = DockApplicationOrder.picks(rows(dock = apps, installed = apps), emptyMap(), 2) { it }
        assertEquals(listOf("a", "b"), picked.map { it.app })
    }

    @Test
    fun `usage is counted per app and per host`() {
        val usage = ApplicationUsage(store, "mac")
        usage.record("a")
        usage.record("a")
        usage.record("b")
        assertEquals(mapOf("a" to 2, "b" to 1), ApplicationUsage(store, "mac").counts)
        assertEquals(emptyMap<String, Int>(), ApplicationUsage(store, "other").counts)
    }
}
