package pl.dmq.peering.session.hosts

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.hosts.HostWaiting.Status
import pl.dmq.peering.session.hosts.HostWaiting.Wait

@OptIn(ExperimentalCoroutinesApi::class)
class HostWaitingTest {
    private val nearby = MutableStateFlow<Set<String>>(emptySet())
    private val dialled = mutableListOf<String>()

    private fun TestScope.waiting() = HostWaiting(backgroundScope, nearby) { dialled += it }

    private fun TestScope.list(vararg hostIds: String) {
        nearby.value = hostIds.toSet()
        runCurrent()
    }

    @Test
    fun theComputerIsDialledWhenItIsListedAndTheWaitIsOver() = runTest {
        val waiting = waiting()
        waiting.begin("studio")
        list("laptop")
        assertEquals(Wait("studio", Status.LOOKING), waiting.wait.value)
        assertEquals(emptyList<String>(), dialled)

        list("laptop", "studio")

        assertEquals(listOf("studio"), dialled)
        assertNull(waiting.wait.value)
    }

    @Test
    fun theWaitEndsAsNotFoundAfterTwentySeconds() = runTest {
        val waiting = waiting()
        waiting.begin("studio")

        advanceTimeBy(19_999)
        assertEquals(Status.LOOKING, waiting.wait.value?.status)

        advanceTimeBy(2)
        assertEquals(Wait("studio", Status.NOT_FOUND), waiting.wait.value)
    }

    @Test
    fun aComputerGivenUpOnIsNotDialledWhenItTurnsUpButItsLineIsTakenDown() = runTest {
        val waiting = waiting()
        waiting.begin("studio")
        advanceTimeBy(20_001)

        list("studio")

        assertEquals(emptyList<String>(), dialled)
        assertNull(waiting.wait.value)
    }

    @Test
    fun aSecondTapMovesTheWaitAndGivesItItsWholeLength() = runTest {
        val waiting = waiting()
        waiting.begin("studio")
        advanceTimeBy(15_000)
        waiting.begin("laptop")

        advanceTimeBy(15_000)
        list("studio")

        assertEquals(Wait("laptop", Status.LOOKING), waiting.wait.value)
        assertEquals(emptyList<String>(), dialled)
    }

    @Test
    fun stoppingEndsTheWaitForGood() = runTest {
        val waiting = waiting()
        waiting.begin("studio")
        waiting.stop()

        list("studio")
        advanceTimeBy(30_000)

        assertNull(waiting.wait.value)
        assertEquals(emptyList<String>(), dialled)
    }

    @Test
    fun forgettingAnotherComputerLeavesTheWaitAlone() = runTest {
        val waiting = waiting()
        waiting.begin("studio")

        waiting.forget("laptop")
        assertEquals("studio", waiting.wait.value?.hostId)

        waiting.forget("studio")
        assertNull(waiting.wait.value)
    }

    @Test
    fun lookingAgainAfterNotFoundStartsAFreshWait() = runTest {
        val waiting = waiting()
        waiting.begin("studio")
        advanceTimeBy(60_000)

        waiting.begin("studio")
        advanceTimeBy(19_999)

        assertEquals(Status.LOOKING, waiting.wait.value?.status)
    }
}
