package pl.dmq.peering.feature.remote

import pl.dmq.peering.R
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

    class General(val id: String, val titleRes: Int, val keyCode: Int, val modifiers: Long = Modifiers.COMMAND)

    private const val SHIFTED = Modifiers.COMMAND or Modifiers.SHIFT

    /** The general shortcuts, in the order the iPhone lists them. Ids match the suggestion ids without their prefix. */
    val shortcuts: List<General> = listOf(
        General("copy", R.string.shortcuts_panel_copy, keyCode = 8),
        General("paste", R.string.shortcuts_panel_paste, keyCode = 9),
        General("cut", R.string.key_strip_cut, keyCode = 7),
        General("undo", R.string.shortcuts_panel_undo, keyCode = 6),
        General("redo", R.string.key_strip_redo, keyCode = 6, modifiers = SHIFTED),
        General("selectall", R.string.shortcuts_panel_select_all, keyCode = 0),
        General("save", R.string.shortcuts_panel_save, keyCode = 1),
        General("find", R.string.shortcuts_panel_find, keyCode = 3),
        General("newtab", R.string.shortcuts_panel_new_tab, keyCode = 17),
        General("reopentab", R.string.key_strip_reopen_tab, keyCode = 17, modifiers = SHIFTED),
        General("reload", R.string.key_strip_reload, keyCode = 15),
    )
}
