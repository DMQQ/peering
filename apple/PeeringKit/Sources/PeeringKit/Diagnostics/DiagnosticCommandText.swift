import RemoteCore

/// What a log may say of a command. Written out case by case, because describing a command prints what it carries: typed text, the clipboard, a display's name.
public enum DiagnosticCommandText {
    /// A sentence for a command that changes what the Mac shows or sends, nil for input and for what only keeps the picture flowing. The same words are logged where the phone sends it and where the Mac receives it, so the two logs can be matched.
    public static func shownChange(_ command: RemoteCommand) -> String? {
        switch command {
        case .setCaptureSource(let source): "show \(source.stableID)"
        case .switchSpace(let direction): "switch space \(direction.rawValue)"
        case .switchToSpace(let display, let index): "switch to space \(index) on display \(display)"
        case .launchApplication(let bundleIdentifier): "launch \(bundleIdentifier)"
        case .raiseApplication(let bundleIdentifier, let windowID): "raise \(bundleIdentifier)\(windowID.map { " window \($0)" } ?? "")"
        case .openNewWindow(let bundleIdentifier): "open a new window of \(bundleIdentifier)"
        case .quitApplication(let bundleIdentifier): "quit \(bundleIdentifier)"
        case .performWindowAction(let windowID, let action): "\(action.rawValue) window \(windowID)"
        case .setVideoEnabled(let enabled): "picture \(enabled ? "on" : "off")"
        case .setPrivacyMode(let enabled): "privacy mode \(enabled ? "on" : "off")"
        case .lockScreen: "lock the screen"
        case .reportDeviceOrientation(let isLandscape): "phone turned to \(isLandscape ? "landscape" : "portrait")"
        case .addVirtualDisplay(_, let width, let height, _): "add a virtual display \(width)x\(height)"
        case .removeVirtualDisplay(let displayID): "remove virtual display \(displayID)"
        case .renameVirtualDisplay(let displayID, _): "rename virtual display \(displayID)"
        default: nil
        }
    }

    /// The name of an enum case without what it carries.
    public static func kind(of value: Any) -> String {
        Mirror(reflecting: value).children.first?.label ?? String(describing: value)
    }
}
