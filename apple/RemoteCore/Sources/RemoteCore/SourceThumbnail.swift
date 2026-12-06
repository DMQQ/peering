import CoreGraphics
import Foundation

/// A picture of one source, for the picker's grid.
public struct SourceThumbnail: Codable, Sendable, Equatable, Hashable {
    /// The largest thumbnail worth carrying: the catalogue is re-sent on every change, so one huge one is a cost on every push.
    public static let maximumByteCount = 32 * 1_024

    /// Pixels, not points, and the pair the tile uses to keep its shape before the image is
    /// decoded: a grid that sized its rows from the pictures would reflow as they arrived.
    public let width: Int
    public let height: Int
    public let jpegData: Data

    public init(width: Int, height: Int, jpegData: Data) {
        self.width = width
        self.height = height
        self.jpegData = jpegData
    }

    /// Refuses an oversize picture rather than truncating it. The caller reads this with `try?`, so
    /// one bad picture costs one tile instead of the catalogue.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        width = try values.decode(Int.self, forKey: .width)
        height = try values.decode(Int.self, forKey: .height)
        jpegData = try values.decode(Data.self, forKey: .jpegData)
        guard jpegData.count <= Self.maximumByteCount else {
            throw DecodingError.dataCorruptedError(
                forKey: .jpegData,
                in: values,
                debugDescription: "Source thumbnail exceeds the protocol limit."
            )
        }
    }

    private enum CodingKeys: String, CodingKey {
        case width, height, jpegData
    }
}
