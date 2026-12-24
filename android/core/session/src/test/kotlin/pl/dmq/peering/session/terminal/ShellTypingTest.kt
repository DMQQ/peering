package pl.dmq.peering.session.terminal

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import pl.dmq.peering.wire.TerminalAttentionKind
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest
import pl.dmq.peering.wire.TerminalSessionInfo
import pl.dmq.peering.wire.toBase64

class ShellTypingTest {
    private val events = mutableListOf<String>()
    private val typing = ShellTyping({ events += "send $it" }, { events += "submitted $it" }, { events += "small" })

    @Test
    fun returnShrinksTheTextAndNotesTheCommandBeforeItIsSent() {
        typing.type("vim")
        typing.enter()
        assertEquals(listOf("send vim", "small", "submitted vim", "send \r"), events)
    }

    @Test
    fun aNewlineFromTheKeyboardIsReturn() {
        typing.type("ls\n")
        assertEquals(listOf("send ls", "submitted ls", "send \r"), events)
    }

    @Test
    fun aLineAKeyTouchedIsNotNoted() {
        typing.type("l")
        typing.press("\t")
        typing.enter()
        assertEquals(listOf("send l", "send \t", "send \r"), events)
    }

    @Test
    fun aHardwareLetterJoinsTheLineAndCtrlCLosesIt() {
        typing.hardwareKey(0, "l", control = false, alt = false, meta = false)
        typing.hardwareKey(TerminalKeyInput.ENTER, "\n", control = false, alt = false, meta = false)
        typing.hardwareKey(0, "c", control = true, alt = false, meta = false)
        typing.enter()
        assertEquals(listOf("send l", "submitted l", "send \r", "send \u0003", "send \r"), events)
        assertFalse(typing.hardwareKey(0, "c", control = false, alt = false, meta = true))
    }

    private val sent = mutableListOf<TerminalRequest>()

    private fun sessions() = TerminalSessions(send = { sent += it }).apply {
        onEvent(TerminalEvent.Snapshot(listOf(TerminalSessionInfo("a", "zsh", true, 80, 24))))
    }

    @Test
    fun aSubmittedCommandRenamesTheTabAndClearsItsMarks() {
        val sessions = sessions()
        sessions.onEvent(TerminalEvent.Attention("a", TerminalAttentionKind.CONFIRMATION, "Continue?"))
        sessions.submitted("a", "x".repeat(300))
        assertEquals(listOf<TerminalRequest>(TerminalRequest.Retitle("a", "x".repeat(200))), sent)
        assertEquals(null, sessions.state.value.selected?.attention)
    }

    @Test
    fun aPasswordIsNeverSentAsACommandName() {
        val sessions = sessions()
        sessions.onEvent(TerminalEvent.Attention("a", TerminalAttentionKind.PASSWORD, "Password:"))
        sessions.submitted("a", "hunter2")
        assertEquals(emptyList<TerminalRequest>(), sent)
    }

    @Test
    fun aLineTypedIntoAFullScreenProgramIsNotACommand() {
        val sessions = sessions()
        sessions.onEvent(TerminalEvent.Output("a", "\u001B[?1049h".toByteArray().toBase64()))
        sessions.submitted("a", "wq")
        assertEquals(emptyList<TerminalRequest>(), sent)
    }
}
