import Darwin
import Foundation
import PeeringKit
import RemoteCore
import os

extension TerminalSessionManager {
    enum PreviewOutcome: Sendable {
        case contents(Data, kind: RemoteFileKind, totalBytes: Int)
        case failure(String)
    }

    func list(id: UUID, requested: String?, sink: @escaping Sink) {
        // Absolute paths only: a relative one resolves against this process's directory, not the shell's.
        let path = requested ?? FileManager.default.homeDirectoryForCurrentUser.path
        guard path.hasPrefix("/") else {
            sink(.browseFailure(
                sessionID: id,
                path: path,
                message: "That is not a path this Mac can open."
            ))
            return
        }
        let directory = URL(fileURLWithPath: path).standardizedFileURL

        // No notice while it waits: the phone's own "Waiting for your Mac" state explains a slow read, and a failure sent here would be drawn as an error.
        let asked = MonotonicStamp()
        FileWork.run(work: { DirectoryListing.entries(in: directory) }) { outcome in
            terminalLog.notice("folder \(outcome.logName, privacy: .public) after \(Int(asked.elapsedSeconds() * 1000)) ms")
            switch outcome {
            case .done(.entries(let entries, let truncated)):
                sink(.directory(
                    sessionID: id,
                    path: directory.path,
                    entries: entries,
                    truncated: truncated
                ))
            case .done(.failure(let message)):
                sink(.browseFailure(sessionID: id, path: directory.path, message: message))
            case .timedOut:
                sink(.browseFailure(sessionID: id, path: directory.path, message: FileWork.timedOutMessage))
            case .busy:
                sink(.browseFailure(sessionID: id, path: directory.path, message: FileWork.busyMessage))
            }
        }
    }

    func read(id: UUID, path: String, sink: @escaping Sink) {
        guard path.hasPrefix("/") else {
            sink(.browseFailure(
                sessionID: id,
                path: path,
                message: "That is not a path this Mac can open."
            ))
            return
        }
        let url = URL(fileURLWithPath: path).standardizedFileURL

        FileWork.run(work: { Self.contents(of: url) }) { outcome in
            switch outcome {
            case .done(.contents(let data, let kind, let totalBytes)):
                Self.send(data, kind: kind, totalBytes: totalBytes, id: id, path: url.path, sink: sink)
            case .done(.failure(let message)):
                sink(.browseFailure(sessionID: id, path: url.path, message: message))
            case .timedOut:
                sink(.browseFailure(sessionID: id, path: url.path, message: FileWork.timedOutMessage))
            case .busy:
                sink(.browseFailure(sessionID: id, path: url.path, message: FileWork.busyMessage))
            }
        }
    }

    /// A file's contents, bounded: its text if it is text, and its bytes if it is a picture. How far it is read and what is sent is ``FilePreviewRead``'s answer.
    static func contents(of url: URL) -> PreviewOutcome {
        let totalBytes: Int
        switch regularFileSize(of: url) {
        case .bytes(let size): totalBytes = size
        case .refused(let message): return .failure(message)
        }

        let handle: FileHandle
        do { handle = try FileHandle(forReadingFrom: url) }
        catch { return .failure(DirectoryListing.message(for: error)) }
        defer { try? handle.close() }

        var data = Data()
        let kind: RemoteFileKind
        do {
            try fill(&data, from: handle, upTo: FilePreviewRead.probeLength(totalBytes: totalBytes))
            guard let sniffed = RemoteFileKind.sniff(prefix: data, path: url.path) else {
                return .failure(
                    "That file is not text, a picture, a video or a PDF, so there is nothing to show here."
                )
            }
            kind = sniffed
            let caps = FilePreviewRead.Caps(text: Self.maximumPreviewBytes, drawn: Self.maximumImagePreviewBytes)
            try fill(&data, from: handle, upTo: FilePreviewRead.byteLimit(
                kind: kind, probedBytes: data.count, totalBytes: totalBytes, caps: caps
            ))
        } catch {
            return .failure(DirectoryListing.message(for: error))
        }

        guard let shown = FilePreviewRead.shown(data, as: kind) else {
            return .failure("That file is not text or a picture, so there is nothing to show here.")
        }
        return .contents(shown, kind: kind, totalBytes: totalBytes)
    }

    private enum FileSize {
        case bytes(Int)
        case refused(String)
    }

    /// Asked before anything is opened: a read of a folder is an error, and one of a fifo or a device may never return.
    private static func regularFileSize(of url: URL) -> FileSize {
        var info = stat()
        var failure: Int32 = 0
        let looked = url.withUnsafeFileSystemRepresentation { pointer -> Int32 in
            guard let pointer else {
                failure = EINVAL
                return -1
            }
            let result = stat(pointer, &info)
            if result != 0 { failure = errno }
            return result
        }
        guard looked == 0 else { return .refused(DirectoryListing.message(forErrno: failure)) }
        guard info.st_mode & S_IFMT == S_IFREG else {
            return .refused("That is not a file, so there is nothing to show here.")
        }
        return .bytes(Int(info.st_size))
    }

    /// Reads on until `data` holds `limit` bytes or the file ends: a read may return less than it was asked for.
    private static func fill(_ data: inout Data, from handle: FileHandle, upTo limit: Int) throws {
        while data.count < limit {
            guard let piece = try handle.read(upToCount: limit - data.count), !piece.isEmpty else { break }
            data.append(piece)
        }
    }

    /// What to tell the phone when the filesystem says no.
    static func changeMessage(for error: any Error) -> String {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain {
            switch error.code {
            case NSFileWriteFileExistsError:
                return "Something with that name is already there."
            case NSFileNoSuchFileError:
                return "That is no longer there."
            case NSFileWriteNoPermissionError, NSFileReadNoPermissionError:
                return DirectoryListing.message(forErrno: EPERM)
            case NSFileWriteVolumeReadOnlyError:
                return "That disk can only be read from, so nothing can be changed on it."
            case NSFileWriteOutOfSpaceError:
                return FileReplacement.message(for: error)
            default:
                break
            }
        }
        if error.domain == NSPOSIXErrorDomain {
            switch Int32(error.code) {
            case ENAMETOOLONG:
                return "That name is too long for this Mac."
            default:
                return DirectoryListing.message(forErrno: Int32(error.code))
            }
        }
        return error.localizedDescription
    }
}
