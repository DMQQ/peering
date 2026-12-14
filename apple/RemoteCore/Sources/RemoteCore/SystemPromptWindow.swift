import Foundation

/// A window on the Mac's screen, reduced to what deciding whether it is a system prompt needs.
public struct WindowFacts: Sendable, Equatable {
    public let ownerName: String
    public let width: Double
    public let height: Double
    public let centerX: Double
    public let centerY: Double

    public init(ownerName: String, width: Double, height: Double, centerX: Double, centerY: Double) {
        self.ownerName = ownerName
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
}
