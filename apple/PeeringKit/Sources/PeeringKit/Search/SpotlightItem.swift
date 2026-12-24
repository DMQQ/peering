import Foundation

/// One thing the search panel can find. The app keeps what to do with it, keyed by `id`.
public struct SpotlightItem: Identifiable, Equatable, Sendable {
    /// In the order the groups are shown.
    public enum Kind: CaseIterable, Sendable {
        case apps, windows, peering, actions, files
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let subtitle: String?

    public init(id: String, kind: Kind, title: String, subtitle: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
    }
}

/// A group of results; `kind` is nil for the recent picks shown before anything is typed.
public struct SpotlightSection: Equatable, Sendable {
    public let kind: SpotlightItem.Kind?
    public let items: [SpotlightItem]
}
