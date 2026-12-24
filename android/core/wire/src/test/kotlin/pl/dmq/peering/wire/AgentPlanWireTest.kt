package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentPlanWireTest {
    private val id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

    @Test
    fun approvingAPlanAndPeekingTravelAsTheMacReadsThem() {
        val requests = listOf(
            AgentRequest.ApprovePlan(id, "a", acceptEditsForTurn = false) to
                """{"approvePlan":{"sessionID":"$id","approvalID":"a","acceptEditsForTurn":false}}""",
            AgentRequest.PeekResumable("c") to """{"peekResumable":{"cliSessionID":"c"}}""",
        )
        for ((request, json) in requests) {
            assertTrue("$request wrote ${request.toJson()}", jsonEquals(request.toJson(), json))
            assertEquals(request, AgentRequest.parse(json))
        }
    }

    @Test
    fun aPeekSkipsAnEventFromANewerMacAndKeepsTheRest() {
        val json = """{"resumablePeek":{"cliSessionID":"c","events":[""" +
            """{"index":1,"payload":{"userPrompt":{"text":"hi"}}},{"index":2,"payload":{"hologram":{}}}]}}"""

        assertEquals(
            AgentEvent.ResumablePeek("c", listOf(AgentStreamEvent(1, AgentStreamPayload.UserPrompt("hi")))),
            AgentEvent.parse(json),
        )
    }
}
