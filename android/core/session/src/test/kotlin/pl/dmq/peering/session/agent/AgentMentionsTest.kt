package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Test

class AgentMentionsTest {
    @Test
    fun leadingAbsoluteMentionsAreTheFiles() {
        assertEquals(AgentMentions.Parts(listOf("/a/one.png", "/b/two.kt"), "look at these"), AgentMentions.split("@/a/one.png @/b/two.kt look at these"))
    }

    @Test
    fun aMentionInsideTheMessageStaysInIt() {
        assertEquals(AgentMentions.Parts(emptyList(), "see @/a/one.png"), AgentMentions.split("see @/a/one.png"))
        assertEquals(AgentMentions.Parts(emptyList(), "@src/x.kt"), AgentMentions.split("@src/x.kt"))
    }

    @Test
    fun aMessageOfFilesOnlyHasNoText() {
        assertEquals(AgentMentions.Parts(listOf("/a/one.png"), ""), AgentMentions.split("@/a/one.png"))
    }
}
