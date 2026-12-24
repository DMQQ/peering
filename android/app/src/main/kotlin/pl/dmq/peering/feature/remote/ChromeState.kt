package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.screen.shortcuts.SuggestionContext

/** The panels that open over the picture, one at a time. */
enum class SessionPanel { SHORTCUTS, TRACKPAD, CLIPBOARD, SOURCES, FILES }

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
    /** Whether the computer is a Mac, which has Mission Control. */
    val macHost: Boolean = true,
    /** The picture is one window or app, so what opens over the desktop is not in it. */
    val oneWindow: Boolean = false,
    /** The app on screen, and what to suggest for it. */
    val bundleId: String? = null,
    val suggestion: SuggestionContext? = null,
    /** The computer's paired id, which the dock's pinned apps are kept under. */
    val hostId: String? = null,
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
    val onClosePanel: () -> Unit,
    val onKeyboard: () -> Unit,
    val onKey: (keyCode: Int, modifiers: Long) -> Unit,
    val onDelete: () -> Unit,
    val onChord: (QuickAction) -> Unit,
    val onNotch: (Int) -> Unit,
    val keyboardKeys: KeyboardKeys,
)
