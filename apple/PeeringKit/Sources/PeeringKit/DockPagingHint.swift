import Foundation

/// What tells a person the dock scrolls sideways: which edge has more pages behind it, and whether it has been shown to move yet.
public struct DockPagingHint: Equatable, Sendable {
    public let hasPrevious: Bool
    public let hasNext: Bool

    /// `current` is the page at the leading edge, `nil` before the scroll view has reported one, which is the first page.
    public init(pageIDs: [String], current: String?) {
        let index = current.flatMap { pageIDs.firstIndex(of: $0) } ?? 0
        hasPrevious = index > 0
        hasNext = index < pageIDs.count - 1
    }

    /// Once per install, and only where there is a page to reveal and the person is still on the first.
    public static func shouldNudge(pageCount: Int, alreadyShown: Bool, isOnFirstPage: Bool) -> Bool {
        pageCount > 1 && !alreadyShown && isOnFirstPage
    }
}
