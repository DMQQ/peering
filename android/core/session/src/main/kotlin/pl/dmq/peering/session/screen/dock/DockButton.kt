package pl.dmq.peering.session.screen.dock

/** A button the dock can hold. [id] is what [DockLayout] stores, the same as the phone's. */
enum class DockButton(val id: String) {
    SOURCES("sources"),
    KEYS("keys"),
    TRACKPAD("trackpad"),
    CLIPBOARD("clipboard"),
    FILES("files"),
    SHORTCUTS("shortcuts"),
    ARROWS("arrows"),
    ESCAPE("escape"),
    TAB("tab"),
    ENTER("enter"),
    DELETE("delete"),
    MISSION_CONTROL("missionControl");

    companion object {
        /** Every button in the order the dock offers them before the person moves any. */
        val ids: List<String> = entries.map { it.id }

        fun fromId(id: String): DockButton? = entries.firstOrNull { it.id == id }
    }
}
