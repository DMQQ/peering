/// What asked for a capture to start. The raw values are also what the Mac's video analytics report.
public enum CaptureTrigger: String, Sendable, CaseIterable {
    case attach, sourceSwitch, rebuild
    /// A replacement started because the asked-for source failed and took the previous capture with it.
    case fallback

    /// Only a start a client asked for gets a replacement: a rebuild has its own retries, and a replacement that failed must not chain into another.
    public var startsReplacementOnFailure: Bool {
        switch self {
        case .attach, .sourceSwitch: true
        case .rebuild, .fallback: false
        }
    }
}
