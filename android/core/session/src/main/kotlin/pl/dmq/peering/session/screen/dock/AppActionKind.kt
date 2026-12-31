package pl.dmq.peering.session.screen.dock

/** What can be done to an app from its card, in the order offered. [BACK_TO_DESKTOP] is for the app in view. The destructive ones come last and are asked about. */
enum class AppActionKind(val isDestructive: Boolean = false) {
    BACK_TO_DESKTOP,
    BRING_UP,
    OPEN,
    NEW_WINDOW,
    CLOSE_WINDOWS(isDestructive = true),
    QUIT(isDestructive = true),
    ;

    companion object {
        fun offered(isRunning: Boolean, hasWindows: Boolean, raises: Boolean, quits: Boolean): List<AppActionKind> = listOfNotNull(
            BRING_UP.takeIf { raises && isRunning },
            OPEN,
            NEW_WINDOW,
            CLOSE_WINDOWS.takeIf { hasWindows },
            QUIT.takeIf { isRunning && quits },
        )
    }
}
