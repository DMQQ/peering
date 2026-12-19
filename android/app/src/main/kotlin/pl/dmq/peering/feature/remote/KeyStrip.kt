package pl.dmq.peering.feature.remote

import pl.dmq.peering.wire.Modifiers

/** What the keyboard card's scrolling row offers: the Mac's own keys, its common shortcuts, or F1 to F12. */
enum class KeyStripMode {
    KEYS, SHORTCUTS, FUNCTION_KEYS;

    /** The mode the row's switch key moves to, in a ring. */
    val next: KeyStripMode get() = entries[(ordinal + 1) % entries.size]
}

/** The keys of the strip that are not modifiers or arrows, as the iPhone's strip lists them. */
object KeyStrip {
    internal const val HOME = 115
    internal const val END = 119
    internal const val PAGE_UP = 116
    internal const val PAGE_DOWN = 121

    /** A key that goes by a word on its face, and the words it is spoken as. */
    class Named(val face: String, val keyCode: Int)

    val navigation: List<Named> = listOf(
        Named("home", HOME),
        Named("end", END),
        Named("pg up", PAGE_UP),
        Named("pg dn", PAGE_DOWN),
    )

    /** The general shortcuts, in the order the iPhone lists them. */
    val shortcuts: List<QuickAction> = listOf(
        QuickAction("copy", "⌘C", "Copy", keyCode = 8, modifiers = Modifiers.COMMAND),
        QuickAction("paste", "⌘V", "Paste", keyCode = 9, modifiers = Modifiers.COMMAND),
        QuickAction("cut", "⌘X", "Cut", keyCode = 7, modifiers = Modifiers.COMMAND),
        QuickAction("undo", "⌘Z", "Undo", keyCode = 6, modifiers = Modifiers.COMMAND),
        QuickAction("redo", "⇧⌘Z", "Redo", keyCode = 6, modifiers = Modifiers.COMMAND or Modifiers.SHIFT),
        QuickAction("selectall", "⌘A", "Select all", keyCode = 0, modifiers = Modifiers.COMMAND),
        QuickAction("save", "⌘S", "Save", keyCode = 1, modifiers = Modifiers.COMMAND),
        QuickAction("find", "⌘F", "Find", keyCode = 3, modifiers = Modifiers.COMMAND),
        QuickAction("newtab", "⌘T", "New tab", keyCode = 17, modifiers = Modifiers.COMMAND),
        QuickAction("reopentab", "⇧⌘T", "Reopen tab", keyCode = 17, modifiers = Modifiers.COMMAND or Modifiers.SHIFT),
        QuickAction("reload", "⌘R", "Reload", keyCode = 15, modifiers = Modifiers.COMMAND),
    )
}
