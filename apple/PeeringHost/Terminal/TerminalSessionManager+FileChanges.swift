import Darwin
import Foundation
import RemoteCore
import os

extension TerminalSessionManager {
    func change(id: UUID, operation: RemoteFileOperation, sink: @escaping Sink) {
        let path: String
        switch operation {
        case .create(let target, _), .rename(let target, _), .delete(let target):
            path = target
        }

        guard path.hasPrefix("/") else {
            sink(.fileOperationFailure(
                sessionID: id,
                path: path,
                message: "That is not a path this Mac can change."
            ))
            return
        }
        let url = URL(fileURLWithPath: path).standardizedFileURL

        DispatchQueue.global(qos: .userInitiated).async {
            switch Self.perform(operation, at: url) {
            case .done(let note):
                sink(.fileOperationDone(sessionID: id, path: path, note: note))
            case .failure(let message):
                sink(.fileOperationFailure(sessionID: id, path: path, message: message))
            }
        }
    }

    enum ChangeOutcome {
        case done(String)
        case failure(String)
    }

    /// Does the work, and says what to put in the log.
    static func perform(_ operation: RemoteFileOperation, at url: URL) -> ChangeOutcome {
        // Qualified: `create` and `rename` are also instance methods.
        switch operation {
        case .create(_, let kind):
            return Self.create(at: url, kind: kind)
        case .rename(_, let name):
            return Self.rename(at: url, to: name)
        case .delete:
            return Self.delete(at: url)
        }
    }

    /// An empty file, or a folder.
    static func create(at url: URL, kind: RemoteEntryKind) -> ChangeOutcome {
        let name = url.lastPathComponent
        guard RemoteFileName.isValid(name) else {
            return .failure("That is not a name a file can have.")
        }
        guard FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else {
            return .failure("That folder is no longer there.")
        }

        switch kind {
        case .folder:
            do {
                try FileManager.default.createDirectory(
                    at: url,
                    withIntermediateDirectories: false
                )
            } catch {
                return .failure(changeMessage(for: error))
            }
            return .done("created folder \(name)")

        case .file:
            // `open` with `O_EXCL`, not `createFile`, whose Bool hides whether the name was taken or permission denied.
            let descriptor = Darwin.open(url.path, O_CREAT | O_EXCL | O_WRONLY, 0o644)
            guard descriptor >= 0 else {
                return .failure(changeMessage(for: NSError(
                    domain: NSPOSIXErrorDomain,
                    code: Int(errno)
                )))
            }
            Darwin.close(descriptor)
            return .done("created file \(name)")
        }
    }

    /// A new name for something already in a folder.
    static func rename(at url: URL, to name: String) -> ChangeOutcome {
        // The check that matters: the phone's own check cannot be trusted.
        guard RemoteFileName.isValid(name) else {
            return .failure("That is not a name a file can have.")
        }
        let renamed = url.deletingLastPathComponent().appendingPathComponent(name)
        guard renamed.path != url.path else {
            return .done("renamed \(url.lastPathComponent) to \(name)")
        }

        do {
            try FileManager.default.moveItem(at: url, to: renamed)
        } catch {
            return .failure(changeMessage(for: error))
        }
        return .done("renamed \(url.lastPathComponent) to \(name)")
    }

    /// A file, or a folder and everything in it.
    static func delete(at url: URL) -> ChangeOutcome {
        let name = url.lastPathComponent
        // No browser row can name the current folder, but a compromised client can.
        guard !pathContains(url.path, FileManager.default.homeDirectoryForCurrentUser.path) else {
            return .failure("That is too much of this Mac to delete.")
        }

        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        let isFolder = values?.isDirectory == true
        // Counted before the move, for the log sentence.
        let contents = isFolder && values?.isSymbolicLink != true
            ? (Self.countInside(url) ?? 1)
            : 1

        do {
            var moved: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &moved)
            return .done(contents == 1
                ? "moved \(name) to the Trash"
                : "moved \(name) and \(contents - 1) more to the Trash")
        } catch {
            return .failure(changeMessage(for: error))
        }
    }

    /// How many entries are inside a folder, itself included, or nothing if it cannot be walked.
    static func countInside(_ url: URL) -> Int? {
        guard let walk = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: nil,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return nil }

        // From one, counting the folder itself; a link counts as one.
        var count = 1
        while walk.nextObject() != nil { count += 1 }
        return count
    }
}
