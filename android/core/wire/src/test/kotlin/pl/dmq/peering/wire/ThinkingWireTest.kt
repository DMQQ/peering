package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Test

class ThinkingWireTest {
    private fun payload(json: String) =
        WireJson.decodeFromString(AgentStreamEvent.serializer(), """{"index":1,"payload":$json}""").payload

    @Test
    fun reasoningReadsAloneAndInsideASubagent() {
        assertEquals(AgentStreamPayload.Thinking("why"), payload("""{"thinking":{"text":"why"}}"""))
        assertEquals(
            AgentStreamPayload.Child("t", AgentStreamPayload.Thinking("why")),
            payload("""{"child":{"parentCallID":"t","event":{"thinking":{"text":"why"}}}}"""),
        )
    }
}
