extension RemoteCommand {
    /// Input that types into whatever has the keyboard: what must be dropped rather than sent when the field it was meant for never took the keyboard, since it may be a password.
    public var isKeystroke: Bool {
        switch self {
        case .keyDown, .keyUp, .textInput: true
        default: false
        }
    }
}
