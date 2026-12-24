package pl.dmq.peering.feature.remote

/** The panels that open over the picture, one at a time. */
enum class SessionPanel { SHORTCUTS, CLIPBOARD, SOURCES, SETTINGS, FILES }

/** Everything the session chrome draws from. */
class ChromeState(
    val shown: Boolean,
    val immersive: Boolean,
    val overlay: SessionOverlayState,
    val status: StatusUi,
    val statusExpanded: Boolean,
    val openPanel: SessionPanel?,
    val keyboardShown: Boolean,
    val profile: ApplicationProfile?,
    /** A finger's stick is on screen, which brings the portrait wheel with it. */
    val stickShown: Boolean = false,
    val mosaic: Boolean = false,
    /** Whether the computer is a Mac, whose Spotlight and Mission Control chords the dock sends. */
    val macChords: Boolean = false,
    /** Whether the computer offers its files, which the dock's Get file opens. */
    val filesAvailable: Boolean = false,
) {
    val wheelShown: Boolean get() = stickShown && !keyboardShown && !mosaic
}

/** Everything the session chrome can ask for. */
class ChromeHandlers(
    val status: StatusActions,
    val onPillTap: () -> Unit,
    val onReveal: () -> Unit,
    val onRetry: () -> Unit,
    val onPanel: (SessionPanel) -> Unit,
    val onKeyboard: () -> Unit,
    val onKey: (keyCode: Int, modifiers: Long) -> Unit,
    val onDelete: () -> Unit,
    val onChord: (QuickAction) -> Unit,
    val onNotch: (Int) -> Unit,
    val keyboardKeys: KeyboardKeys,
)
