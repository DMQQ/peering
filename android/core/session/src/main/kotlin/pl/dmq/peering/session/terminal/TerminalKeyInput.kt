package pl.dmq.peering.session.terminal

/** What a hardware keyboard's key sends a shell. Key codes are Android's `KeyEvent` values. */
object TerminalKeyInput {
    const val UP = 19
    const val DOWN = 20
    const val LEFT = 21
    const val RIGHT = 22
    const val TAB = 61
    const val ENTER = 66
    const val BACKSPACE = 67
    const val PAGE_UP = 92
    const val PAGE_DOWN = 93
    const val ESCAPE = 111
    const val FORWARD_DELETE = 112
    const val HOME = 122
    const val END = 123
    const val NUMPAD_ENTER = 160

    private val named = mapOf(
        ENTER to "\r", NUMPAD_ENTER to "\r", ESCAPE to "\u001B", BACKSPACE to "\u007F", TAB to "\t",
        HOME to "\u001B[H", PAGE_UP to "\u001B[5~", FORWARD_DELETE to "\u001B[3~", END to "\u001B[F", PAGE_DOWN to "\u001B[6~",
        RIGHT to "\u001B[C", LEFT to "\u001B[D", DOWN to "\u001B[B", UP to "\u001B[A",
    )

    /** [characters] is what the key types with no Ctrl or Alt held. Null when the key is not the shell's. */
    fun bytes(keyCode: Int, characters: String, control: Boolean = false, alt: Boolean = false, meta: Boolean = false): String? {
        if (meta) return null
        named[keyCode]?.let { return it }
        if (characters.isEmpty()) return null
        if (control) controlCode(characters[0])?.let { return it }
        return if (alt) "\u001B$characters" else characters
    }

    /** Ctrl clears the top bits of a letter or of one of `@ [ \ ] ^ _`, and Space stands in for `@`. Any other key has no control code. */
    private fun controlCode(typed: Char): String? {
        val key = typed.uppercaseChar()
        return if (key == ' ' || key in '@'..'_') (key.code and 0x1F).toChar().toString() else null
    }
}
