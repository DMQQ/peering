package pl.dmq.peering.wire

import kotlinx.serialization.SerializationException
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** An enum value a newer host sent that this build has no name for: what it costs, field by field, as on the iPhone. */
class UnknownEnumValueTest {
    private fun session(id: String, extra: String = "", state: String = "idle") =
        """{"id":"$id","agentID":"claude","title":"t","directory":"/","state":"$state","lastIndex":3,"createdAt":1.5$extra}"""

    private fun display(id: Int, kind: String = "display", source: String = """{"display":{"_0":$id}}""") =
        """{"id":"display:$id","kind":"$kind","title":"Screen $id","source":$source,"pixelSize":[1920,1080]}"""

    @Test
    fun readsAsNothingInAnOptionalFieldAndKeepsTheRestOfTheMessage() {
        val info = WireJson.decodeFromString<AgentSessionInfo>(session("a", ""","permissionMode":"telepathy","model":"opus""""))

        assertNull(info.permissionMode)
        assertEquals("opus", info.model)
    }

    @Test
    fun isLeftOutOfAListOfChoicesAndTheRestAreKept() {
        val info = WireJson.decodeFromString<AgentSessionInfo>(session("a", ""","permissionModes":["manual","telepathy","plan"]"""))

        assertEquals(listOf(AgentPermissionMode.MANUAL, AgentPermissionMode.PLAN), info.permissionModes)
    }

    @Test
    fun isNotWhatAValueOfTheWrongTypeIsTakenFor() {
        for (extra in listOf(""","permissionMode":7""", ""","permissionModes":["manual",7]""", ""","permissionModes":"manual"""")) {
            assertThrows(extra, SerializationException::class.java) { WireJson.decodeFromString<AgentSessionInfo>(session("a", extra)) }
        }
    }

    @Test
    fun anOptionalFieldThisBuildKnowsStillReadsAndWritesAsBefore() {
        val json = session("a", ""","permissionMode":"plan","permissionModes":["manual","plan"]""")
        val info = WireJson.decodeFromString<AgentSessionInfo>(json)

        assertEquals(AgentPermissionMode.PLAN, info.permissionMode)
        assertTrue(jsonEquals(WireJson.encodeToString(info), json))
        assertFalse(WireJson.encodeToString(WireJson.decodeFromString<AgentSessionInfo>(session("a"))).contains("permissionMode"))
        assertNull(WireJson.decodeFromString<AgentSessionInfo>(session("a", ""","permissionMode":null""")).permissionMode)
    }

    @Test
    fun anAgentSnapshotKeepsTheSessionsWhoseStateThisBuildKnows() {
        val snapshot = AgentEvent.parse("""{"snapshot":{"_0":[${session("a")},${session("b", state = "dreaming")},${session("c", state = "working")}]}}""")

        assertEquals(listOf("a", "c"), (snapshot as AgentEvent.Snapshot).sessions.map { it.id })
    }

    @Test
    fun aSingleSessionInAStateThisBuildDoesNotKnowCostsItsMessage() {
        assertThrows(SwiftEnumException::class.java) { AgentEvent.parse("""{"created":{"_0":${session("b", state = "dreaming")}}}""") }
    }

    @Test
    fun aSnapshotWithABrokenSessionIsStillRefused() {
        val broken = """{"id":"x","state":"idle"}"""

        assertThrows(SerializationException::class.java) { AgentEvent.parse("""{"snapshot":{"_0":[${session("a")},$broken]}}""") }
    }

    @Test
    fun aCatalogueKeepsEverySourceThisBuildKnows() {
        val catalog = CaptureCatalog.parse(
            """{"displays":[${display(1)},${display(2, kind = "hologram")},${display(3, source = """{"hologram":{"_0":3}}""")},${display(4)}],"applications":[],"windows":[]}""",
        )

        assertEquals(listOf("display:1", "display:4"), catalog.displays.map { it.id })
    }

    @Test
    fun aCatalogueWithABrokenSourceIsStillRefused() {
        val broken = """{"id":"display:9","kind":"display"}"""

        assertThrows(SerializationException::class.java) { CaptureCatalog.parse("""{"displays":[${display(1)},$broken]}""") }
    }

    @Test
    fun readsAsTheValueThatAlreadyMeansSomethingElseWhereTheEnumHasOne() {
        val step = WireJson.decodeFromString<AgentPlanStep>("""{"text":"ship it","status":"blocked"}""")
        val failure = PreviewProxyEvent.parse("""{"failure":{"id":4,"reason":"hauntedPort"}}""")

        assertEquals(AgentPlanStep("ship it", AgentPlanStepStatus.PENDING), step)
        assertEquals(PreviewProxyEvent.Failure(4, PreviewFailure.FAILED), failure)
    }

    @Test
    fun aClipboardOfAKindThisBuildHasNoNameForIsNotTakenForText() {
        assertFalse(WireJson.decodeFromString<ClipboardPayload>("""{"kind":"file","text":"a.txt"}""").hasKnownKind)
        for (known in listOf("""{"text":"old host"}""", """{"kind":"text","text":"t"}""", """{"kind":"image","image":"AQID"}""")) {
            assertTrue(known, WireJson.decodeFromString<ClipboardPayload>(known).hasKnownKind)
        }
    }
}
