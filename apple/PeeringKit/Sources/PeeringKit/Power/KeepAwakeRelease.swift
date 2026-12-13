/// Who let go of the keep-awake hold while its switches stay on. Each comes back differently, so the pane can say why the Mac sleeps.
public enum KeepAwakeRelease: Sendable, Equatable {
    case notReleased
    /// From the release prompt or the menu: holds again when a device connects or a switch is touched.
    case byUser
    /// Hosting stopped, so nobody needs the Mac held: holds again when hosting starts.
    case hostStopped

    public var isReleased: Bool { self != .notReleased }
}

/// Why the switches are on and the Mac is still not held.
public enum KeepAwakeWithholding: Sendable, Equatable {
    case onBattery
    case releasedByUser
    case hostStopped
    case outsideHours(resumesAtHour: Int)
}
