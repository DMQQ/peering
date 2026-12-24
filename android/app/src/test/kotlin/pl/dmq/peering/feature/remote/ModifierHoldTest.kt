package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.KeyDown
import pl.dmq.peering.wire.KeyUp
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.RemoteCommand

class ModifierHoldTest {
    private val sink = RecordingCommandSink()
    private val presenter = KeyboardPresenter(sink)
    private val command = StickyModifier.COMMAND

    private val down = KeyDown(55, Modifiers(Modifiers.COMMAND))
    private val up = KeyUp(55, Modifiers(0))
    private val tab = listOf(KeyDown(48, Modifiers(Modifiers.COMMAND)), KeyUp(48, Modifiers(Modifiers.COMMAND)))

    private fun latch() = presenter.latches.value.getValue(command)

    @Test
    fun `a press and lift with no key between leaves the modifier latched`() {
        presenter.onModifierPress(command)
        presenter.onModifierLift(command, timeMs = 0)

        assertEquals(listOf<RemoteCommand>(down), sink.sent)
        assertEquals(ModifierLatch.LATCHED, latch())
    }

    @Test
    fun `a held modifier covers every key and lets go with the finger`() {
        presenter.onModifierPress(command)
        presenter.sendKey(48)
        presenter.sendKey(48)
        presenter.onModifierLift(command, timeMs = 0)

        assertEquals(listOf<RemoteCommand>(down) + tab + tab + up, sink.sent)
        assertEquals(ModifierLatch.OFF, latch())
    }

    @Test
    fun `a second touch with no key releases a latched modifier`() {
        presenter.onModifierPress(command)
        presenter.onModifierLift(command, timeMs = 0)
        presenter.onModifierPress(command)
        presenter.onModifierLift(command, timeMs = 5_000)

        assertEquals(listOf<RemoteCommand>(down, up), sink.sent)
    }

    @Test
    fun `a combo key sends with the latched modifiers and then releases them, locked ones too`() {
        presenter.onModifierTap(command, 0)
        presenter.onModifierTap(command, 100)

        presenter.sendCombo(48)

        assertEquals(listOf<RemoteCommand>(down) + tab + up, sink.sent)
        assertEquals(ModifierLatch.OFF, latch())
    }

    @Test
    fun `a finger lifting after a combo released its modifier does not press it again`() {
        presenter.onModifierPress(command)
        presenter.sendCombo(48)
        presenter.onModifierLift(command, timeMs = 0)

        assertEquals(listOf<RemoteCommand>(down) + tab + up, sink.sent)
        assertEquals(ModifierLatch.OFF, latch())
    }
}
