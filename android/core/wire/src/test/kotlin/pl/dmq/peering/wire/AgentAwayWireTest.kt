package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentAwayWireTest {
    private val id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

    private val requests = listOf(
        AgentRequest.Queue(id, "t") to """{"queue":{"sessionID":"$id","text":"t"}}""",
        AgentRequest.Unqueue(id, 0, "t") to """{"unqueue":{"sessionID":"$id","index":0,"text":"t"}}""",
        AgentRequest.spendingCap(id, AgentSpendingCap(costUSD = 2.5, contextPercent = 80)) to
            """{"setSpendingCap":{"sessionID":"$id","cap":{"costUSD":2.5,"contextPercent":80}}}""",
        AgentRequest.spendingCap(id, null) to """{"setSpendingCap":{"sessionID":"$id"}}""",
        AgentRequest.spendingCap(id, AgentSpendingCap()) to """{"setSpendingCap":{"sessionID":"$id"}}""",
        AgentRequest.ReleaseHeld(id) to """{"releaseHeld":{"sessionID":"$id"}}""",
        AgentRequest.SetAlertPreference(decisionsOnly = true) to """{"setAlertPreference":{"decisionsOnly":true}}""",
    )

    @Test
    fun eachRequestTravelsAsTheMacReadsIt() {
        for ((request, json) in requests) {
            assertTrue("$request wrote ${request.toJson()}", jsonEquals(request.toJson(), json))
            assertEquals(request, AgentRequest.parse(json))
        }
    }

    @Test
    fun theQueueReadsAsTheMacWritesIt() {
        val event = AgentEvent.parse("""{"queueChanged":{"sessionID":"$id","prompts":["a","b"]}}""")

        assertEquals(AgentEvent.QueueChanged(id, listOf("a", "b")), event)
    }
}
