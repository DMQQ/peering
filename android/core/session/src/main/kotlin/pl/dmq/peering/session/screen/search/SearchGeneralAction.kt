package pl.dmq.peering.session.screen.search

import pl.dmq.peering.wire.Modifiers

/** The key presses offered whatever is on screen, in the order iOS lists them. */
enum class SearchGeneralAction(val id: String, val symbol: SearchSymbol, val keyCode: Int, val modifiers: Long = Modifiers.COMMAND) {
    COPY("general.copy", SearchSymbol.COPY, 8),
    PASTE("general.paste", SearchSymbol.PASTE, 9),
    CUT("general.cut", SearchSymbol.CUT, 7),
    UNDO("general.undo", SearchSymbol.UNDO, 6),
    REDO("general.redo", SearchSymbol.REDO, 6, Modifiers.COMMAND or Modifiers.SHIFT),
    SELECT_ALL("general.selectall", SearchSymbol.SELECT_ALL, 0),
    SAVE("general.save", SearchSymbol.SAVE, 1),
    FIND("general.find", SearchSymbol.FIND, 3),
    NEW_TAB("general.newtab", SearchSymbol.NEW_TAB, 17),
    REOPEN_TAB("general.reopentab", SearchSymbol.REOPEN_TAB, 17, Modifiers.COMMAND or Modifiers.SHIFT),
    CLOSE("general.close", SearchSymbol.CLOSE, 13),
    NEW_WINDOW("general.newwindow", SearchSymbol.NEW_WINDOW, 45),
    RELOAD("general.reload", SearchSymbol.RELOAD, 15),
    QUIT("general.quit", SearchSymbol.QUIT, 12),
    SPOTLIGHT("general.spotlight", SearchSymbol.SPOTLIGHT, 49),
    MISSION_CONTROL("general.missioncontrol", SearchSymbol.MISSION_CONTROL, 126, Modifiers.CONTROL),
    SCREENSHOT("general.screenshot", SearchSymbol.SCREENSHOT, 21, Modifiers.COMMAND or Modifiers.SHIFT),
}
