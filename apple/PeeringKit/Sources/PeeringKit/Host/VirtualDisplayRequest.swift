import CoreGraphics
import Foundation

/// What a phone asked a new display to be, made safe to hand to the window server.
public enum VirtualDisplayRequest {
    /// For each side. Guards against absurd requests; the display itself floors at 2.
    static let minimumSide = 200
    static let maximumSide = 3000
    static let maximumNameLength = 80

    public static func size(width: Int, height: Int) -> CGSize {
        CGSize(
            width: min(max(width, minimumSide), maximumSide),
            height: min(max(height, minimumSide), maximumSide)
        )
    }

    /// Empty when the phone sent nothing usable.
    public static func cleanedName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumNameLength))
    }

    public static func name(_ requested: String, serial: UInt32) -> String {
        let cleaned = cleanedName(requested)
        return cleaned.isEmpty ? "Peering Display \(serial)" : cleaned
    }
}
