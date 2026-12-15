import Foundation

/// A window on the Mac's screen, reduced to what deciding whether it is a system prompt needs.
public struct WindowFacts: Sendable, Equatable {
    public let ownerName: String
    public let ownerPID: Int32
    public let width: Double
    public let height: Double
    public let centerX: Double
    public let centerY: Double

    public init(ownerName: String, ownerPID: Int32 = 0, width: Double, height: Double, centerX: Double, centerY: Double) {
        self.ownerName = ownerName
        self.ownerPID = ownerPID
        self.width = width
        self.height = height
        self.centerX = centerX
        self.centerY = centerY
    }
}

/// Finds the password or Touch ID dialog among the windows on screen. It belongs to a system process, so a picture of one app or window never contains it.
public enum SystemPromptWindow {
    static let owners: Set<String> = ["SecurityAgent", "coreautha", "CoreServicesUIAgent", "UserNotificationCenter"]
    static let minimumWidth = 120.0
    static let minimumHeight = 80.0

    /// Size separates a dialog from the hairline and badge windows these processes also own.
    public static func first(in windows: [WindowFacts]) -> WindowFacts? {
        windows.first {
            owners.contains($0.ownerName) && $0.width >= minimumWidth && $0.height >= minimumHeight
        }
    }

    static let maximumTextLength = 400

    /// The dialog's lines of text as one passage for the phone: in order, each once, blank ones dropped. Capped, because the reason is written by whichever app asked.
    public static func text(from lines: [String]) -> String? {
        var seen: Set<String> = []
        let kept = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !kept.isEmpty else { return nil }
        return String(kept.joined(separator: "\n").prefix(maximumTextLength))
    }
}
