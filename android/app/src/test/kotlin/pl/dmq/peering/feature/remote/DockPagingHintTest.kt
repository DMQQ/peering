package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore

class DockPagingHintTest {
    @Test
    fun theFirstPageHasMoreBehindItsTrailingEdgeOnly() {
        assertEquals(DockPagingHint(hasPrevious = false, hasNext = true), DockPagingHint.of(pageCount = 3, current = 0))
    }

    @Test
    fun aMiddlePageHasMoreOnBothEdges() {
        assertEquals(DockPagingHint(hasPrevious = true, hasNext = true), DockPagingHint.of(pageCount = 3, current = 1))
    }

    @Test
    fun theLastPageHasMoreBehindItsLeadingEdgeOnly() {
        assertEquals(DockPagingHint(hasPrevious = true, hasNext = false), DockPagingHint.of(pageCount = 3, current = 2))
    }

    @Test
    fun aDockWithOnePageShowsNoEdge() {
        assertEquals(DockPagingHint(hasPrevious = false, hasNext = false), DockPagingHint.of(pageCount = 1, current = 0))
    }

    @Test
    fun theNudgeRunsOnceOnTheFirstPageWhenThereIsAnotherPage() {
        assertTrue(DockPagingHint.shouldNudge(pageCount = 2, alreadyShown = false, isOnFirstPage = true))
        assertFalse(DockPagingHint.shouldNudge(pageCount = 1, alreadyShown = false, isOnFirstPage = true))
        assertFalse(DockPagingHint.shouldNudge(pageCount = 2, alreadyShown = true, isOnFirstPage = true))
        assertFalse(DockPagingHint.shouldNudge(pageCount = 2, alreadyShown = false, isOnFirstPage = false))
    }

    @Test
    fun theNudgeIsRememberedInTheStoreAcrossInstances() {
        val store = MapStore()
        assertFalse(DockNudgeMemory(store).wasShown())
        DockNudgeMemory(store).markShown()
        assertTrue(DockNudgeMemory(store).wasShown())
    }

    private class MapStore : KeyValueStore {
        private val values = mutableMapOf<String, String>()
        override fun read(key: String): String? = values[key]
        override fun write(key: String, value: String) {
            values[key] = value
        }
    }
}
