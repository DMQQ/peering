package pl.dmq.peering.session.unlock

import pl.dmq.peering.wire.KeyDown
import pl.dmq.peering.wire.KeyUp
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.TextInput

/** A macOS virtual keycode and whether Shift must be held to get the character from it. */
data class MacKey(val code: Int, val needsShift: Boolean)

/** The keystrokes that type a password on the lock screen or into a password window. */
object MacUnlockKeystrokes {
    private const val SHIFT = 56
    private const val RETURN = 36
    private val none = Modifiers(0L)

    /** Shift, sent first and alone, wakes a sleeping display without typing a character. */
    val wake: List<RemoteCommand> = listOf(KeyDown(SHIFT, none), KeyUp(SHIFT, none))

    /** Physical keys where the layout has one, text injection for the rest. Ends with Return. */
    fun typing(password: String, key: (Int) -> MacKey? = UsKeys::of): List<RemoteCommand> {
        val commands = mutableListOf<RemoteCommand>()
        var index = 0
        while (index < password.length) {
            val codepoint = password.codePointAt(index)
            index += Character.charCount(codepoint)
            val mapped = key(codepoint)
            if (mapped == null) {
                commands += TextInput(String(Character.toChars(codepoint)))
            } else {
                val modifiers = if (mapped.needsShift) Modifiers(Modifiers.SHIFT) else none
                commands += KeyDown(mapped.code, modifiers)
                commands += KeyUp(mapped.code, modifiers)
            }
        }
        commands += KeyDown(RETURN, none)
        commands += KeyUp(RETURN, none)
        return commands
    }
}

/** US layout only: the phone does not know which layout the computer uses, so characters outside this table travel as text. */
object UsKeys {
    private val plain = mapOf(
        'a' to 0, 's' to 1, 'd' to 2, 'f' to 3, 'h' to 4, 'g' to 5, 'z' to 6, 'x' to 7, 'c' to 8, 'v' to 9, 'b' to 11,
        'q' to 12, 'w' to 13, 'e' to 14, 'r' to 15, 'y' to 16, 't' to 17, 'o' to 31, 'u' to 32, 'i' to 34, 'p' to 35,
        'l' to 37, 'j' to 38, 'k' to 40, 'n' to 45, 'm' to 46,
        '1' to 18, '2' to 19, '3' to 20, '4' to 21, '5' to 23, '6' to 22, '7' to 26, '8' to 28, '9' to 25, '0' to 29,
        '-' to 27, '=' to 24, '[' to 33, ']' to 30, '\\' to 42, ';' to 41, '\'' to 39, '`' to 50, ',' to 43, '.' to 47, '/' to 44,
        ' ' to 49, '\n' to 36, '\r' to 36, '\t' to 48,
    )

    /** What shift turns each of these keys into. */
    private val shifted = mapOf(
        '!' to 18, '@' to 19, '#' to 20, '$' to 21, '%' to 23, '^' to 22, '&' to 26, '*' to 28, '(' to 25, ')' to 29,
        '_' to 27, '+' to 24, '{' to 33, '}' to 30, '|' to 42, ':' to 41, '"' to 39, '~' to 50, '<' to 43, '>' to 47, '?' to 44,
    )

    fun of(codepoint: Int): MacKey? {
        if (codepoint !in 0..0x7F) return null
        val character = codepoint.toChar()
        shifted[character]?.let { return MacKey(it, needsShift = true) }
        val lowered = character.lowercaseChar()
        val code = plain[lowered] ?: return null
        return MacKey(code, needsShift = character.isUpperCase())
    }
}
