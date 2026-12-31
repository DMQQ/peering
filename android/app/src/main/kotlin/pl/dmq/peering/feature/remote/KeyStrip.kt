package pl.dmq.peering.feature.remote

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.KeyboardDoubleArrowDown
import androidx.compose.material.icons.outlined.KeyboardDoubleArrowUp
import androidx.compose.material.icons.outlined.VerticalAlignBottom
import androidx.compose.material.icons.outlined.VerticalAlignTop
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.search.SearchSymbol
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

    class Named(val titleRes: Int, val icon: ImageVector, val keyCode: Int)

    val navigation: List<Named> = listOf(
        Named(R.string.key_strip_home, Icons.Outlined.VerticalAlignTop, HOME),
        Named(R.string.key_strip_end, Icons.Outlined.VerticalAlignBottom, END),
        Named(R.string.key_strip_page_up, Icons.Outlined.KeyboardDoubleArrowUp, PAGE_UP),
        Named(R.string.key_strip_page_down, Icons.Outlined.KeyboardDoubleArrowDown, PAGE_DOWN),
    )

    class General(val titleRes: Int, val symbol: SearchSymbol, val keyCode: Int, val modifiers: Long = Modifiers.COMMAND)

    private const val SHIFTED = Modifiers.COMMAND or Modifiers.SHIFT

    /** The general shortcuts, in the order the iPhone lists them. */
    val shortcuts: List<General> = listOf(
        General(R.string.shortcuts_panel_copy, SearchSymbol.COPY, keyCode = 8),
        General(R.string.shortcuts_panel_paste, SearchSymbol.PASTE, keyCode = 9),
        General(R.string.key_strip_cut, SearchSymbol.CUT, keyCode = 7),
        General(R.string.shortcuts_panel_undo, SearchSymbol.UNDO, keyCode = 6),
        General(R.string.key_strip_redo, SearchSymbol.REDO, keyCode = 6, modifiers = SHIFTED),
        General(R.string.shortcuts_panel_select_all, SearchSymbol.SELECT_ALL, keyCode = 0),
        General(R.string.shortcuts_panel_save, SearchSymbol.SAVE, keyCode = 1),
        General(R.string.shortcuts_panel_find, SearchSymbol.FIND, keyCode = 3),
        General(R.string.shortcuts_panel_new_tab, SearchSymbol.NEW_TAB, keyCode = 17),
        General(R.string.key_strip_reopen_tab, SearchSymbol.REOPEN_TAB, keyCode = 17, modifiers = SHIFTED),
        General(R.string.key_strip_reload, SearchSymbol.RELOAD, keyCode = 15),
    )
}
