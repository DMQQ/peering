import CoreGraphics
import Foundation

/// One display's desktops and which is on screen. Identified by (display, position in its ordered list).
public struct SpaceDisplay: Codable, Sendable, Equatable, Identifiable {
    public let displayID: UInt32

    /// How many Spaces this display has. Sent rather than counted from ``previews``, which is
    /// sparse: a desktop never visited since the host started still has to be offered.
    public let count: Int

    /// 1-based index of this display's active desktop, in this display's own numbering, or `nil`
    /// when the display is showing a fullscreen application, where no desktop is current.
    public let current: Int?

    /// Sparse: a Space with no entry has never been visited since the host started, or could not be captured.
    public let previews: [SpacePreview]

    public var id: UInt32 { displayID }

    public init(displayID: UInt32, count: Int, current: Int?, previews: [SpacePreview] = []) {
        self.displayID = displayID
        self.count = count
        self.current = current
        self.previews = previews
    }

    public func preview(for index: Int) -> SpacePreview? {
        previews.first { $0.index == index }
    }

    private enum CodingKeys: String, CodingKey {
        case displayID, count, current, previews
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayID = try container.decode(UInt32.self, forKey: .displayID)
        count = try container.decode(Int.self, forKey: .count)
        // Absent means a fullscreen application is on screen, so there is no fallback.
        current = try container.decodeIfPresent(Int.self, forKey: .current)
        previews = try container.decodeIfPresent([SpacePreview].self, forKey: .previews) ?? []
    }
}
