import Foundation

/// Something worth lifting off the Mac's screen onto the phone, found in the text read from a frame.
public struct ScreenTextItem: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        case code, link, email, path, error, other
    }

    public let kind: Kind
    public let value: String
    /// A short name the model gave it; `nil` for what the rules found.
    public let label: String?

    public var id: String { "\(kind.rawValue):\(value)" }

    public init(kind: Kind, value: String, label: String? = nil) {
        self.kind = kind
        self.value = value
        self.label = label
    }

    public var url: URL? {
        switch kind {
        case .link: value.contains("://") ? URL(string: value) : URL(string: "https://\(value)")
        case .email: URL(string: "mailto:\(value)")
        default: nil
        }
    }
}
