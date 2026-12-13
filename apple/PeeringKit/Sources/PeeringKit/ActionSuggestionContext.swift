import Foundation

/// What the phone knows about the Mac's frontmost app when it picks suggested actions.
public struct ActionSuggestionContext: Sendable, Hashable {
    public static let maximumCount = 6

    public let applicationName: String
    public let bundleID: String?
    public let windowTitle: String?
    public let isTyping: Bool

    public init(applicationName: String, bundleID: String?, windowTitle: String?, isTyping: Bool) {
        self.applicationName = applicationName
        self.bundleID = bundleID
        self.windowTitle = windowTitle?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.isTyping = isTyping
    }

    /// Titles that differ only in counts, symbols or a document name past the first words share an answer, so a ticking unread count
    /// or a terminal's spinner glyph does not ask again.
    public var cacheKey: String {
        let coarseTitle = (windowTitle ?? "")
            .lowercased()
            .filter { $0.isLetter || $0.isWhitespace }
            .split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .joined(separator: " ")
        return [bundleID ?? applicationName, coarseTitle, isTyping ? "typing" : "idle"].joined(separator: "|")
    }

    /// The app and whether it is typed into, without the window: what a remembered answer still fits.
    public var applicationKey: String {
        [bundleID ?? applicationName, isTyping ? "typing" : "idle"].joined(separator: "|")
    }

    public static let instructions = """
        You pick keyboard shortcuts for someone controlling a Mac from their phone. \
        Choose the actions they are most likely to want next in the app described. \
        Answer only with ids from the list you are given, most useful first, at most six.
        """

    public func prompt(offering actions: [SuggestedAction]) -> String {
        var lines = ["App: \(applicationName)"]
        if let bundleID { lines.append("Bundle id: \(bundleID)") }
        if let windowTitle { lines.append("Window title: \(windowTitle)") }
        lines.append(isTyping ? "A text field has keyboard focus." : "No text field has focus.")
        lines.append("Actions (id: purpose):")
        lines += actions.map { "\($0.id): \($0.purpose)" }
        return lines.joined(separator: "\n")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
