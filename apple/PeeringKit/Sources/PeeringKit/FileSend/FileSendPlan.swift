import Foundation
import RemoteCore

/// What becomes of each item someone sends from the Mac: an offer to the phone, or a reason it cannot go. Decided from facts the Mac reads off the disk, so the rule is testable without one.
public struct FileSendPlan: Equatable, Sendable {
    /// One dropped or chosen item, as read from the disk.
    public struct Item: Equatable, Sendable {
        public var path: String
        public var isFolder: Bool
        /// Nil for a folder, and for a file whose size could not be read.
        public var byteCount: Int64?
        public var isReadable: Bool

        public init(path: String, isFolder: Bool, byteCount: Int64?, isReadable: Bool) {
            self.path = path
            self.isFolder = isFolder
            self.byteCount = byteCount
            self.isReadable = isReadable
        }

        public var name: String {
            (path as NSString).lastPathComponent
        }
    }

    public enum Refusal: Equatable, Sendable {
        /// Past what the phone downloads (``FileDownloadLimits/maximumBytes``).
        case tooLarge(name: String)
        case unreadable(name: String)
    }

    public private(set) var offers: [FileOffer] = []
    public private(set) var refusals: [Refusal] = []

    /// A folder's size is known only once the Mac zips it, so the zip's own limit refuses one too large, as the Files screen's folder downloads already are.
    public init(items: [Item], makeID: () -> UUID = UUID.init) {
        for item in items {
            if !item.isReadable {
                refusals.append(.unreadable(name: item.name))
            } else if !item.isFolder, let bytes = item.byteCount, bytes > FileDownloadLimits.maximumBytes {
                refusals.append(.tooLarge(name: item.name))
            } else {
                offers.append(FileOffer(id: makeID(), name: item.name, path: item.path, byteCount: item.isFolder ? nil : item.byteCount, isFolder: item.isFolder))
            }
        }
    }
}
