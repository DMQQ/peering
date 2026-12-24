package pl.dmq.peering.session.screen.search

import pl.dmq.peering.wire.CaptureSource

/** What a pick does. */
sealed interface SearchAction {
    /** A running app, brought up by its bundle when it has one. */
    data class Raise(val source: CaptureSource, val bundleIdentifier: String?) : SearchAction

    data class Launch(val bundleIdentifier: String) : SearchAction

    data class Show(val source: CaptureSource) : SearchAction

    data class Desktop(val displayId: Long, val index: Int) : SearchAction

    data class OpenChat(val sessionId: String) : SearchAction

    data class OpenTerminal(val sessionId: String) : SearchAction

    data class Press(val keyCode: Int, val modifiers: Long) : SearchAction

    /** Asked about first, so not a plain key press. */
    data object Quit : SearchAction

    data object Lock : SearchAction

    data class File(val path: String, val isDirectory: Boolean) : SearchAction
}

/** The mark drawn for an entry that has no picture of its own. */
enum class SearchSymbol {
    APP, WINDOW, DISPLAY, DESKTOP, CHAT, TERMINAL, FOLDER, FILE, COPY, PASTE, CUT, UNDO, REDO, SELECT_ALL, SAVE, FIND,
    NEW_TAB, REOPEN_TAB, CLOSE, NEW_WINDOW, RELOAD, QUIT, SPOTLIGHT, MISSION_CONTROL, SCREENSHOT, SEARCH, LOCK,
}

/** A search result with what the card needs to draw it and what a tap does. [iconData] is a base64 PNG. */
data class SearchEntry(val item: SearchItem, val symbol: SearchSymbol, val action: SearchAction, val iconData: String? = null)
