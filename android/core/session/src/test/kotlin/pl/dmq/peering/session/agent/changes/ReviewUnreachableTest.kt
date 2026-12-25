package pl.dmq.peering.session.agent.changes

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.AgentChangesReport

class ReviewUnreachableTest {
    private val source = ReviewSource("a", "chat", "/p", report = null, loading = true, reachable = false)

    @Test
    fun anUnreachableComputerIsNotAskedAboutAndCountsAsUnanswered() {
        val queue = ReviewQueue.of(listOf(source), ReviewMarks())
        assertEquals(ReviewGroup.Status.UNREACHABLE, queue.groups.single().status)
        assertEquals(1, queue.unansweredChatCount)
        assertEquals(false, queue.checking)
    }
}
