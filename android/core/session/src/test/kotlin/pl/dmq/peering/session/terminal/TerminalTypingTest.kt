package pl.dmq.peering.session.terminal

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TerminalTypingTest {
    @Test
    fun aTypedLineIsHandedOverOnReturnWithCorrectionsApplied() {
        val line = TypedLine()
        line.type("lss")
        line.delete()
        line.type(" -a")
        assertEquals("ls -a", line.submit())
        assertNull(line.submit())
    }

    @Test
    fun aLineEditedWithKeysThePhoneCannotFollowIsNotReported() {
        val line = TypedLine()
        line.type("vim")
        line.abandon()
        line.type("x")
        assertNull(line.submit())
        line.type("pwd")
        assertEquals("pwd", line.submit())
    }

    @Test
    fun arrowsAndEditingKeysBecomeTheShellsSequences() {
        assertEquals("\u001B[A", bytes(TerminalKeyInput.UP))
        assertEquals("\t", bytes(TerminalKeyInput.TAB, "\t"))
        assertEquals("\u001B", bytes(TerminalKeyInput.ESCAPE))
        assertEquals("\u007F", bytes(TerminalKeyInput.BACKSPACE))
        assertEquals("\r", bytes(TerminalKeyInput.ENTER, "\n"))
        assertEquals("\u001B[3~", bytes(TerminalKeyInput.FORWARD_DELETE))
    }

    @Test
    fun controlAndAltLettersAreEncodedAndMetaSendsNothing() {
        assertEquals("\u0003", TerminalKeyInput.bytes(31, "c", control = true))
        assertEquals("\u001Bb", TerminalKeyInput.bytes(30, "b", alt = true))
        assertNull(TerminalKeyInput.bytes(30, "b", meta = true))
    }

    @Test
    fun controlWithAKeyThatIsNotALetterSendsItsControlCode() {
        val expected = mapOf(" " to "\u0000", "[" to "\u001B", "\\" to "\u001C", "]" to "\u001D", "C" to "\u0003", "1" to "1")
        assertEquals(expected, expected.mapValues { (typed, _) -> TerminalKeyInput.bytes(0, typed, control = true) })
    }

    @Test
    fun aPlainCharacterGoesAsItselfAndABareModifierSendsNothing() {
        assertEquals("a", bytes(29, "a"))
        assertNull(bytes(59, ""))
    }

    @Test
    fun aFullScreenProgramAsksForSmallText() {
        listOf(
            "claude", "codex", "opencode", "hermes", "gemini", "vim notes.txt", "  htop  ", "/opt/homebrew/bin/claude",
            "sudo vim /etc/hosts", "FOO=1 claude --continue",
        ).forEach { assertTrue(it, TerminalProgram.prefersSmallText(it)) }
    }

    @Test
    fun theArgumentsAreNotTheProgram() {
        listOf("grep vim ~/.zshrc", "echo \"claude\"", "ls -la", "").forEach { assertFalse(it, TerminalProgram.prefersSmallText(it)) }
    }

    private fun bytes(keyCode: Int, characters: String = "") = TerminalKeyInput.bytes(keyCode, characters)
}
