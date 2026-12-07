import Foundation

/// The application in front on the Mac and its focused window, so the phone knows what is being used when it watches a whole display.
/// Sent only to a client that set ``ClientHello/supportsFrontmostApp``.
public struct FrontmostApp: Codable, Sendable, Equatable {
    public var name: String?
    public var bundleIdentifier: String?
    /// Private to the person: never logged unredacted.
    public var windowTitle: String?

    public init(name: String?, bundleIdentifier: String?, windowTitle: String? = nil) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.windowTitle = windowTitle
    }
}
