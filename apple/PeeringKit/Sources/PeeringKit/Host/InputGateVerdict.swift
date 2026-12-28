import RemoteCore

/// What the gate does with a command that nothing is holding: post it now, or hold it and what follows until the Mac is ready for it.
///
/// Pure. What it needs to know of the Mac it asks through the closures, and only what the command makes matter: a pointer move asks nothing.
public enum InputGateVerdict: Sendable, Equatable {
    case pass
    /// Its window is on a desktop the Mac is not showing.
    case holdUntilOnDesktop(windowID: UInt32)
    /// Another app has taken the keyboard since the picture was chosen.
    case holdWhileRaising(CaptureSource)
    /// The Touch ID dialog is up and has no password field yet.
    case holdForTouchIDDialog(TouchIDDialog)

    public init(
        for kind: InputCommand.Kind, from source: CaptureSource?,
        windowIsOnScreen: (UInt32) -> Bool,
        isBehindAnotherApp: (CaptureSource) -> Bool,
        unadvancedTouchIDDialog: () -> TouchIDDialog?
    ) {
        guard kind.startsInteraction else {
            self = .pass
            return
        }
        // The desktop first: raising an app or pressing a dialog's button means nothing before the Mac shows the window.
        if case .window(let windowID)? = source, !windowIsOnScreen(windowID) {
            self = .holdUntilOnDesktop(windowID: windowID)
        } else if kind.needsFocus, let source, isBehindAnotherApp(source) {
            self = .holdWhileRaising(source)
        } else if kind.isTyping, let dialog = unadvancedTouchIDDialog() {
            self = .holdForTouchIDDialog(dialog)
        } else {
            self = .pass
        }
    }
}
