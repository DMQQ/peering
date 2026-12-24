import Foundation

/// What a pick from search is waiting on, for the "Opening" note over the picture.
public enum SearchOpening: Equatable, Sendable {
    case source(String)
    case application(String)

    static let shortest: TimeInterval = 0.5

    public func isOver(shownSourceID: String?, isLaunchPending: Bool, elapsed: TimeInterval) -> Bool {
        guard elapsed >= Self.shortest else { return false }
        guard elapsed < PendingLaunches.timeout else { return true }
        switch self {
        case .source(let id): return shownSourceID == id
        case .application: return !isLaunchPending
        }
    }
}
