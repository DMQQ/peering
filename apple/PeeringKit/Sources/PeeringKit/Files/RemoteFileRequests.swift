import Foundation
import RemoteCore

/// The write and the change in the air through each shell, and what the last of each failed with. One of each per shell: the Mac answers by naming the path it was given, so two in flight would be two answers that match one record.
public struct RemoteFileRequests: Equatable, Sendable {
    public var writes: [UUID: RemoteFileWrite]
    /// Kept apart by door: a failed save is a file to correct, a failed upload a file to choose again.
    public var saveFailures: [UUID: String]
    public var uploadFailures: [UUID: String]
    public var changes: [UUID: RemoteFileChange]
    public var changeFailures: [UUID: String]

    public init(
        writes: [UUID: RemoteFileWrite] = [:], saveFailures: [UUID: String] = [:], uploadFailures: [UUID: String] = [:],
        changes: [UUID: RemoteFileChange] = [:], changeFailures: [UUID: String] = [:]
    ) {
        self.writes = writes
        self.saveFailures = saveFailures
        self.uploadFailures = uploadFailures
        self.changes = changes
        self.changeFailures = changeFailures
    }

    public enum Answer: Sendable, Equatable {
        case wrote(path: String, totalBytes: Int)
        case writeFailed(path: String, message: String)
        /// `path` echoes what was sent: the old path for a rename.
        case changed(path: String, note: String)
        case changeFailed(path: String, message: String)

        /// The answer `event` is and the shell it came through, or nil for any other event.
        public static func read(_ event: TerminalEvent) -> (shell: UUID, answer: Answer)? {
            switch event {
            case .wroteFile(let id, let path, let totalBytes): (id, .wrote(path: path, totalBytes: totalBytes))
            case .writeFailure(let id, let path, let message): (id, .writeFailed(path: path, message: message))
            case .fileOperationDone(let id, let path, let note): (id, .changed(path: path, note: note))
            case .fileOperationFailure(let id, let path, let message): (id, .changeFailed(path: path, message: message))
            default: nil
            }
        }
    }

    public enum Effect: Sendable, Equatable {
        /// Open the saved file again, so the editor shows what is on disk.
        case readBack(path: String)
        case endUpload(path: String, FileUploadOutcomes.Outcome)
        case list(folder: String)
        /// The answer may be to one entry of a folder being sent, which then moves on.
        case finishFolderEntry(path: String, FolderUploadEntry.Outcome)
        /// What the change did to the tree is still to be followed in the listings held.
        case finishChange(RemoteFileChange)
        case note(Note)
    }

    /// A line for the session's log, left as its parts for the app to word.
    public enum Note: Sendable, Equatable {
        case wrote(name: String, bytes: Int)
        /// The Mac's own sentence.
        case said(String)
    }

    /// Moves the record and hands back what is left to do, in the order it is to be done. An answer is matched on its path as well as its shell: the panel may have moved on, and a late one must not be taken for the request now in the air.
    /// - Parameter folderIsRunning: whether a folder is being sent through this shell, which makes a write one file of many.
    public mutating func handle(_ answer: Answer, through id: UUID, folderIsRunning: Bool) -> [Effect] {
        switch answer {
        case .wrote(let path, let totalBytes):
            guard let write = takeWrite(of: path, through: id) else { return [] }
            return wrote(write, totalBytes: totalBytes, through: id, folderIsRunning: folderIsRunning)
        case .writeFailed(let path, let message):
            guard let write = takeWrite(of: path, through: id) else { return [] }
            return failed(write, saying: message, through: id, folderIsRunning: folderIsRunning)
        case .changed(let path, let note):
            guard let change = takeChange(of: path, through: id) else { return [] }
            changeFailures.removeValue(forKey: id)
            return [.finishChange(change), .finishFolderEntry(path: path, .done), .note(.said(note))]
        case .changeFailed(let path, let message):
            guard let change = takeChange(of: path, through: id) else { return [] }
            changeFailures[id] = message
            var effects: [Effect] = [.finishFolderEntry(path: path, .failed(message))]
            // A delete that did not land may still have emptied part of a folder, and nothing here can tell what the disk looks like now.
            if case .delete = change.operation { effects.append(.list(folder: Self.folder(of: path))) }
            return effects
        }
    }

    private mutating func wrote(_ write: RemoteFileWrite, totalBytes: Int, through id: UUID, folderIsRunning: Bool) -> [Effect] {
        saveFailures.removeValue(forKey: id)
        uploadFailures.removeValue(forKey: id)
        var effects: [Effect] = []
        switch write.door {
        case .save:
            effects.append(.readBack(path: write.path))
        case .upload:
            effects.append(.endUpload(path: write.path, .written))
            // One file of a folder run leaves the question to the end of the run: two hundred files would be two hundred listings of one directory.
            if !folderIsRunning { effects.append(.list(folder: Self.folder(of: write.path))) }
        }
        let name = write.path.split(separator: "/").last.map(String.init) ?? write.path
        return effects + [.finishFolderEntry(path: write.path, .done), .note(.wrote(name: name, bytes: totalBytes))]
    }

    private mutating func failed(_ write: RemoteFileWrite, saying message: String, through id: UUID, folderIsRunning: Bool) -> [Effect] {
        var effects: [Effect] = []
        switch write.door {
        case .save:
            saveFailures[id] = message
        case .upload:
            effects.append(.endUpload(path: write.path, .failed(message)))
            // The shell's upload failure is drawn over the folder as a whole, and one unreadable file inside a folder is one entry's outcome.
            if !folderIsRunning { uploadFailures[id] = message }
        }
        return effects + [.finishFolderEntry(path: write.path, .failed(message)), .note(.said(message))]
    }

    private mutating func takeWrite(of path: String, through id: UUID) -> RemoteFileWrite? {
        guard let write = writes[id], write.path == path else { return nil }
        writes.removeValue(forKey: id)
        return write
    }

    private mutating func takeChange(of path: String, through id: UUID) -> RemoteFileChange? {
        guard let change = changes[id], change.path == path else { return nil }
        changes.removeValue(forKey: id)
        return change
    }

    private static func folder(of path: String) -> String {
        (path as NSString).deletingLastPathComponent
    }
}
