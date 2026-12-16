package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.AgentToolCall

class ToolCallLineTest {
    private fun call(title: String = "Run", detail: String? = null, filePath: String? = null) =
        AgentToolCall(id = "t", name = "Bash", title = title, detail = detail, filePath = filePath)

    @Test
    fun aCommandIsItsFirstNonEmptyLine() {
        assertEquals("npm test", ToolCallLine.of(call(detail = "\n  npm test  \nthen more")))
    }

    @Test
    fun aFileChangeNamesTheFileNotItsPath() {
        assertEquals("Main.kt", ToolCallLine.of(call(filePath = "/src/app/Main.kt")))
    }

    @Test
    fun aLongLineIsCutWithAnEllipsis() {
        val line = ToolCallLine.of(call(detail = "x".repeat(200)))!!

        assertEquals(ToolCallLine.MAX_LENGTH, line.length)
        assertTrue(line.endsWith("…"))
    }

    @Test
    fun theTitleIsTheLastResortAndNothingNamedGivesNull() {
        assertEquals("Run", ToolCallLine.of(call()))
        assertNull(ToolCallLine.of(call(title = "  ")))
    }
}
