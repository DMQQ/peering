package pl.dmq.peering.feature.remote

import pl.dmq.peering.wire.Modifiers

/** A key chord one button sends: the chord is the mark on the button and [label] the word under it. [confirms] asks first. */
data class QuickAction(
    val id: String,
    val chord: String,
    val label: String,
    val keyCode: Int,
    val modifiers: Long,
    val confirms: Boolean = false,
)

/** The edit chords the landscape rail and the trackpad offer. Quit can lose unsaved work, so it asks first. */
object QuickActions {
    private const val COPY = 8
    private const val PASTE = 9
    private const val UNDO = 6
    private const val CUT = 7
    private const val Q = 12
    private const val F4 = 118

    val defaults: List<QuickAction> = of(windows = false)

    fun of(windows: Boolean): List<QuickAction> {
        fun edit(id: String, letter: String, label: String, keyCode: Int) =
            QuickAction(id, if (windows) "Ctrl+$letter" else "⌘$letter", label, keyCode, Modifiers.COMMAND)
        val quit = if (windows) {
            QuickAction("quit", "Alt+F4", "Quit", F4, Modifiers.OPTION, confirms = true)
        } else {
            QuickAction("quit", "⌘Q", "Quit", Q, Modifiers.COMMAND, confirms = true)
        }
        return listOf(edit("copy", "C", "Copy", COPY), edit("paste", "V", "Paste", PASTE), edit("undo", "Z", "Undo", UNDO), edit("cut", "X", "Cut", CUT), quit)
    }
}
