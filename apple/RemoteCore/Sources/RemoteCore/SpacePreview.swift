import CoreGraphics
import Foundation

/// One desktop, as the host last saw it: a snapshot, since ScreenCaptureKit only captures what is on the display.
public struct SpacePreview: Codable, Sendable, Equatable, Identifiable {
    public let index: Int
    public let width: Int
    public let height: Int
    public let jpegData: Data

    public var id: Int { index }

    public init(index: Int, width: Int, height: Int, jpegData: Data) {
        self.index = index
        self.width = width
        self.height = height
        self.jpegData = jpegData
    }
}
