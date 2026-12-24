package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FileSearchWireTest {
    private val id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

    @Test
    fun theRequestTravelsAsTheMacReadsIt() {
        val request = TerminalRequest.SearchFiles(id, "note")

        assertTrue(jsonEquals(request.toJson(), """{"searchFiles":{"sessionID":"$id","query":"note"}}"""))
        assertEquals(request, TerminalRequest.parse(request.toJson()))
    }

    @Test
    fun theAnswerReadsAsTheMacWritesIt() {
        val json = """{"fileMatches":{"sessionID":"$id","query":"note","matches":[{"path":"/Users/x/a","isDirectory":false}]}}"""

        assertEquals(TerminalEvent.FileMatches(id, "note", listOf(RemoteFileMatch("/Users/x/a", false))), TerminalEvent.parse(json))
    }
}
