package pl.dmq.peering.session.terminal

/**
 * Typing straight into a shell: every key goes out at once, and the line is followed alongside so Return can hand the
 * finished command to [submitted].
 */
class ShellTyping(
    private val send: (String) -> Unit,
    private val submitted: (String) -> Unit,
    private val preferSmallText: () -> Unit,
) {
    private val line = TypedLine()

    /** Text from the soft keyboard or dictation. A newline in it is Return. */
    fun type(text: String) {
        text.split('\n').forEachIndexed { index, part ->
            if (index > 0) enter()
            if (part.isNotEmpty()) {
                line.type(part)
                send(part)
            }
        }
    }

    fun delete() {
        line.delete()
        send(DELETE)
    }

    fun enter() {
        line.submit()?.let {
            // Before the Return: a full-screen program lays out for eighty columns, which only the smallest size holds.
            if (TerminalProgram.prefersSmallText(it)) preferSmallText()
            submitted(it)
        }
        send(RETURN)
    }

    /** A key that is not text, from the key bar or the keys panel. */
    fun press(bytes: String) {
        line.abandon()
        send(bytes)
    }

    /** A hardware keyboard's key, as [TerminalKeyInput] names it. False when it is not the shell's. */
    fun hardwareKey(keyCode: Int, characters: String, control: Boolean, alt: Boolean, meta: Boolean): Boolean {
        val bytes = TerminalKeyInput.bytes(keyCode, characters, control, alt, meta) ?: return false
        when (bytes) {
            RETURN -> enter()
            DELETE -> delete()
            characters -> type(bytes)
            else -> press(bytes)
        }
        return true
    }

    private companion object {
        const val RETURN = "\r"
        const val DELETE = "\u007F"
    }
}
