import Citadel
import Foundation
import NIO
import NIOFoundationCompat

/// What a save asks of the server's files.
protocol SSHWritableFiles {
    func exists(_ path: String) async -> Bool
    /// Replaces the whole file and keeps its mode, or makes a new one only its owner can read.
    /// Throws ``SSHFileOpenRefused`` when nothing was touched.
    func write(_ contents: Data, to path: String, asNewPrivateFile isNew: Bool) async throws
    func remove(_ path: String) async throws
}

struct SSHFileOpenRefused: Error {
    let underlying: any Error
}

/// Replaces a file without a moment in which neither version is whole. Opening it for writing empties it, so a link lost halfway used to leave a stump: the new version is on the server under another name first, and goes once the file holds it.
/// Not a rename over the original: that would change its owner and mode, and turn a link into a plain file.
struct SSHFileSave {
    let files: any SSHWritableFiles

    func replace(_ path: String, with contents: Data) async throws {
        do {
            guard await files.exists(path) else {
                return try await files.write(contents, to: path, asNewPrivateFile: false)
            }
            let copy = Self.copyPath(for: path)
            guard try await writeCopy(contents, to: copy) else {
                return try await files.write(contents, to: path, asNewPrivateFile: false)
            }
            try await overwrite(path, with: contents, copy: copy)
        } catch let refused as SSHFileOpenRefused {
            throw refused.underlying
        }
    }

    /// - Returns: false where the folder takes no new files, which is no reason to refuse a save into a file that can be written.
    private func writeCopy(_ contents: Data, to copy: String) async throws -> Bool {
        do {
            try await files.write(contents, to: copy, asNewPrivateFile: true)
            return true
        } catch is SSHFileOpenRefused {
            return false
        } catch {
            // A full disk ends here, with the original untouched.
            try? await files.remove(copy)
            throw error
        }
    }

    private func overwrite(_ path: String, with contents: Data, copy: String) async throws {
        do {
            try await files.write(contents, to: path, asNewPrivateFile: false)
        } catch let refused as SSHFileOpenRefused {
            try? await files.remove(copy)
            throw refused
        } catch {
            let name = copy.split(separator: "/").last.map(String.init) ?? copy
            throw SSHSessionError.browse("The save did not finish, so the file may be incomplete. The whole new version is next to it as \(name).")
        }
        try? await files.remove(copy)
    }

    static func copyPath(for path: String) -> String {
        let nameStart = path.lastIndex(of: "/").map(path.index(after:)) ?? path.startIndex
        return "\(path[..<nameStart]).\(path[nameStart...]).peering-\(UUID().uuidString.prefix(8))"
    }
}

struct SFTPWritableFiles: SSHWritableFiles {
    let sftp: SFTPClient

    func exists(_ path: String) async -> Bool {
        (try? await sftp.getAttributes(at: path)) != nil
    }

    func write(_ contents: Data, to path: String, asNewPrivateFile isNew: Bool) async throws {
        var attributes = SFTPFileAttributes.none
        if isNew { attributes.permissions = 0o600 }
        let file: SFTPFile
        do {
            file = try await sftp.openFile(
                filePath: path, flags: isNew ? [.write, .create, .forceCreate] : [.write, .create, .truncate], attributes: attributes
            )
        } catch {
            throw SSHFileOpenRefused(underlying: error)
        }
        do {
            // `SFTPFile.write` splits into 32 KB pieces itself, so the whole buffer can be handed over.
            try await file.write(ByteBuffer(data: contents), at: 0)
            try await file.close()
        } catch {
            try? await file.close()
            throw error
        }
    }

    func remove(_ path: String) async throws {
        try await sftp.remove(at: path)
    }
}
