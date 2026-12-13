import Foundation

/// A file or folder someone on the Mac sent to the phone. The phone fetches it with the downloads it already makes from the Files screen, by `path`, so the offer carries only what the phone shows before the person accepts.
/// Sent only to a client that set ``ClientHello/acceptsFileOffers``.
public struct FileOffer: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// Absolute, on the Mac.
    public var path: String
    /// Nil for a folder: its size is known only once the Mac has zipped it.
    public var byteCount: Int64?
    public var isFolder: Bool

    public init(id: UUID = UUID(), name: String, path: String, byteCount: Int64?, isFolder: Bool) {
        self.id = id
        self.name = name
        self.path = path
        self.byteCount = byteCount
        self.isFolder = isFolder
    }
}
