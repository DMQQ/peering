package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.clipboard.ClipboardPush
import pl.dmq.peering.wire.LockScreen
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.MouseDown
import pl.dmq.peering.wire.MouseUp
import pl.dmq.peering.wire.PushClipboard
import pl.dmq.peering.wire.RequestClipboard
import pl.dmq.peering.wire.SetPrivacyMode

/**
 * What every control of the session screen does, in one place. The screen builds its handlers from this and holds no logic of its own.
 */
class RemoteActions(
    private val model: RemoteModel,
    private val input: CommandSink,
    private val screen: SessionScreenState,
    private val keyboard: KeyboardPresenter,
) {
    fun sendKey(keyCode: Int, modifiers: Long = 0L) = keyboard.sendKey(keyCode, modifiers)

    fun lock() = input.send(LockScreen)

    fun toggleDark() {
        val darkened = !model.privacyMode.value
        model.privacyMode.value = darkened
        input.send(SetPrivacyMode(darkened))
    }

    fun click(button: MouseButton) {
        input.send(MouseDown(button))
        input.send(MouseUp(button))
    }

    fun paste(text: String) {
        input.send(PushClipboard(text))
        keyboard.sendExactKey(PASTE_KEY, Modifiers.COMMAND)
    }

    fun send(text: String) = input.send(PushClipboard(text))

    /** Puts a picture on the computer's clipboard, and pastes it when [paste]. While observing nothing is sent. */
    fun sendImage(png: ByteArray, paste: Boolean): ClipboardPush {
        val result = model.clipboard.sendImage(png)
        if (paste && result == ClipboardPush.Sent) keyboard.sendExactKey(PASTE_KEY, Modifiers.COMMAND)
        return result
    }

    fun requestHostClipboard() = input.send(RequestClipboard)

    fun runMacro(macro: Macro) = keyboard.sendKey(macro.keyCode, macro.modifiers)

    private companion object {
        const val PASTE_KEY = 9
    }
}
