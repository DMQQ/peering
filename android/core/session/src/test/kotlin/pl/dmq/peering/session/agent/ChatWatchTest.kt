package pl.dmq.peering.session.agent

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ChatWatchTest {
    private val asked = TranscriptRow.User(1, "hi")
    private val replied = TranscriptRow.AssistantText(2, "done")

    @Test
    fun offeredAfterAReplyToTheLastQuestion() {
        assertTrue(ChatWatch.isOffered(idle = true, listOf(asked, replied)))
    }

    @Test
    fun notOfferedWhileWorking() {
        assertFalse(ChatWatch.isOffered(idle = false, listOf(asked, replied)))
    }

    @Test
    fun anEarlierReplyDoesNotCountForANewQuestion() {
        assertFalse(ChatWatch.isOffered(idle = true, listOf(asked, replied, TranscriptRow.User(3, "more"))))
    }
}
