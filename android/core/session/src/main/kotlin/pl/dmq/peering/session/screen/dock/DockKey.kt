package pl.dmq.peering.session.screen.dock

import pl.dmq.peering.session.screen.shortcuts.ComboKeys
import pl.dmq.peering.wire.Modifiers

/** A key a custom dock button can press. */
data class DockKey(val keyCode: Int, val name: String) {
    companion object {
        const val DEFAULT_KEY_CODE = 0

        private val named = listOf(
            36 to "↩", 48 to "⇥", 49 to "␣", 51 to "⌫", 53 to "esc",
            123 to "←", 124 to "→", 125 to "↓", 126 to "↑",
            122 to "F1", 120 to "F2", 99 to "F3", 118 to "F4", 96 to "F5", 97 to "F6",
            98 to "F7", 100 to "F8", 101 to "F9", 109 to "F10", 103 to "F11", 111 to "F12",
        ).map { DockKey(it.first, it.second) }

        private val characters: List<DockKey> = run {
            val byLabel = ComboKeys.all.associateBy { it.label }
            "abcdefghijklmnopqrstuvwxyz0123456789-=[];',./`\\".uppercase().map { character ->
                val label = character.toString()
                DockKey(byLabel.getValue(label).keyCode, label)
            }
        }

        val all: List<DockKey> = named + characters

        private val marks = listOf(
            Modifiers.CONTROL to "⌃", Modifiers.OPTION to "⌥", Modifiers.SHIFT to "⇧", Modifiers.COMMAND to "⌘",
        )

        /** The modifiers in the Mac's order, then the key. */
        fun chord(keyCode: Int, modifiers: Modifiers): String {
            val held = marks.filter { modifiers.bits and it.first != 0L }.joinToString("") { it.second }
            return held + (all.firstOrNull { it.keyCode == keyCode }?.name ?: "?")
        }
    }
}
