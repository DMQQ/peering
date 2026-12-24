import Foundation

/// What a pick from search is waiting on, for the "Opening" note over the picture.
public enum SearchOpening: Equatable, Sendable {
    case source(String)
    case application(String)
    /// Raised within a display that is already shown: the Mac sends nothing to say it is done.
    case raised

    static let shortest: TimeInterval = 0.5
    static let raisedDuration: TimeInterval = 1.2

    public func isOver(shownSourceID: String?, isLaunchPending: Bool, elapsed: TimeInterval) -> Bool {
        guard elapsed >= Self.shortest else { return false }
        guard elapsed < PendingLaunches.timeout else { return true }
        switch self {
        case .source(let id): return shownSourceID == id
        case .application: return !isLaunchPending
        case .raised: return elapsed >= Self.raisedDuration
        }
    }
}
