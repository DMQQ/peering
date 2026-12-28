import Foundation
import RemoteCore

extension TerminalSessionManager {
    /// A file being written, between the request that opened it and the piece that closes it: where it goes and what has reached the disk. How much has arrived is the manager's ``UploadLedger``'s to count.
    /// What is not a `let` is touched only on ``TerminalSessionManager/writeIO``, the one serial queue pieces are appended on.
    final class PendingWrite: @unchecked Sendable {
        let ownerClientID: String
        let path: String
        /// Resolved at open: the scratch file must share its directory, since a rename across volumes is a non-atomic copy.
        let target: URL
        let staging: URL
        var handle: FileHandle?
        /// The first thing that went wrong writing to disk, if anything did.
        var failure: String?
        /// What the client said the whole file hashes to, if it said.
        let expectedMD5: String?
        var checksum = FileChecksum()

        init(ownerClientID: String, path: String, expectedMD5: String? = nil, target: URL, staging: URL) {
            self.expectedMD5 = expectedMD5
            self.ownerClientID = ownerClientID
            self.path = path
            self.target = target
            self.staging = staging
        }

        /// Pieces already queued behind this call find `failure` set and write nothing, instead of reopening the file.
        func discard() {
            failure = failure ?? "discarded"
            try? handle?.close()
            handle = nil
            try? FileManager.default.removeItem(at: staging)
        }
    }

    /// One terminal's write to one path.
    struct WriteKey: Hashable, Sendable {
        let sessionID: UUID
        let path: String
    }
}
