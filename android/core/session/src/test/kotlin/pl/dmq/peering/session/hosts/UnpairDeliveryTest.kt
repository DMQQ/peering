@file:OptIn(ExperimentalCoroutinesApi::class)

package pl.dmq.peering.session.hosts

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.flows.TestSchedulerClock
import pl.dmq.peering.session.ports.DiscoveredHost
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PeerAddress

class UnpairDeliveryTest {
    private val store = object : KeyValueStore {
        private val values = HashMap<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) { values[key] = value }
    }
    private val owed = OwedUnpairs(store)
    private val studio = DiscoveredHost("studio", "Studio", 21, PeerAddress("192.0.2.10", 7000))
    private var nearby = emptyList<DiscoveredHost>()
    private var inUse = emptySet<String>()
    private val told = mutableListOf<String>()
    private var answer: suspend () -> Boolean = { true }

    private fun TestScope.delivery() = UnpairDelivery(
        owed, TestSchedulerClock(testScheduler), backgroundScope, { nearby }, { inUse },
    ) { host, _ ->
        told += host.id
        answer()
    }

    @Test
    fun aComputerAwayWhenForgottenIsToldOnceItIsBack() = runTest {
        val delivery = delivery()
        delivery.owe("studio", byteArrayOf(1), farewell = null)
        runCurrent()
        assertEquals(emptyList<String>(), told)

        nearby = listOf(studio)
        delivery.deliver()
        runCurrent()

        assertEquals(listOf("studio"), told)
        assertNull(owed.keyOf("studio"))
    }

    @Test
    fun aComputerToldOverItsOpenSessionIsNotDialled() = runTest {
        nearby = listOf(studio)
        delivery().owe("studio", byteArrayOf(1)) { true }
        runCurrent()

        assertEquals(emptyList<String>(), told)
        assertNull(owed.keyOf("studio"))
    }

    @Test
    fun aFarewellThatDidNotLeaveIsFollowedByADial() = runTest {
        nearby = listOf(studio)
        delivery().owe("studio", byteArrayOf(1)) { false }
        runCurrent()

        assertEquals(listOf("studio"), told)
    }

    @Test
    fun aComputerThatRefusesIsNotDialledAtEveryReport() = runTest {
        nearby = listOf(studio)
        answer = { false }
        val delivery = delivery()
        delivery.owe("studio", byteArrayOf(1), farewell = null)
        runCurrent()
        delivery.deliver()
        runCurrent()
        assertEquals(1, told.size)

        advanceTimeBy(60_001)
        delivery.deliver()
        runCurrent()
        assertEquals(2, told.size)
        assertTrue(owed.keyOf("studio") != null)
    }

    /** Told while the person pairs again, the computer would drop the new pairing. */
    @Test
    fun pairingAgainStopsTheRequestUnderWayAndEndsTheDebtOnlyWhenPaired() = runTest {
        nearby = listOf(studio)
        val stopped = CompletableDeferred<Unit>()
        answer = { try { awaitCancellation() } finally { stopped.complete(Unit) } }
        val delivery = delivery()
        delivery.owe("studio", byteArrayOf(1), farewell = null)
        runCurrent()
        assertFalse(stopped.isCompleted)

        delivery.pause("studio")
        inUse = setOf("studio")
        advanceTimeBy(120_000)
        delivery.deliver()
        runCurrent()

        assertTrue(stopped.isCompleted)
        assertEquals(1, told.size)
        assertTrue(owed.keyOf("studio") != null)

        delivery.paired("studio")
        assertNull(owed.keyOf("studio"))
    }
}
