import Foundation
import PeeringKit
import RemoteCore

/// The Mac's answers about files, each handed to the method that files it. The shell events are ``apply(terminal:)``'s.
extension MacSession {
    func apply(terminalFile event: TerminalEvent) {
        switch event {
        case .fileMatches(_, let query, let matches):
            fileSearch = (query, matches)
        case .directory(let id, let path, let entries, let truncated):
            apply(directory: id, path: path, entries: entries, truncated: truncated)
        case .fileRange(let id, let path, let offset, let totalBytes, let data, let md5):
            apply(fileRange: id, path: path, offset: offset, totalBytes: totalBytes, data: data, md5: md5)
        case .archiveReady(let id, let folder, let archivePath, _):
            apply(archiveReady: id, folder: folder, archivePath: archivePath)
        case .transferFailure(let id, let path, let message):
            apply(transferFailure: id, path: path, message: message)
        case .browseFailure(let id, let path, let message):
            apply(browseFailure: id, path: path, message: message)
        case .fileContents(let id, let path, let kind, let offset, let totalBytes, let data, let isLast):
            apply(fileContents: id, path: path, kind: kind, offset: offset, totalBytes: totalBytes, data: data, isLast: isLast)
        case .wroteFile(let id, let path, let totalBytes):
            apply(wroteFile: id, path: path, totalBytes: totalBytes)
        case .writeFailure(let id, let path, let message):
            apply(writeFailure: id, path: path, message: message)
        case .fileOperationDone(let id, let path, let note):
            apply(fileOperationDone: id, path: path, note: note)
        case .fileOperationFailure(let id, let path, let message):
            apply(fileOperationFailure: id, path: path, message: message)
        case .agents, .snapshot, .created, .renamed, .output, .attention, .commandFinished, .exited, .closed, .failed:
            break
        }
    }

    private func apply(directory id: UUID, path: String, entries: [RemoteDirectoryEntry], truncated: Bool) {
        let key = RemoteDirectoryKey(terminalID: id, path: path)
        directories[key] = RemoteDirectory(entries: entries, isTruncated: truncated)
        pendingDirectories.remove(key)
        browseFailures.removeValue(forKey: key)
        // The one answer that can move a browser: the first request of one names no path, and
        // this is where the Mac's home folder becomes a path the breadcrumbs can be built from
        // and the next request can name. Every other answer is to a folder already settled on.
        if browsingPaths[id] == nil { browsingPaths[id] = path }
        let unresolved = RemoteDirectoryKey(terminalID: id, path: nil)
        pendingDirectories.remove(unresolved)
        browseFailures.removeValue(forKey: unresolved)
    }

    private func apply(browseFailure id: UUID, path: String, message: String) {
        let key = RemoteDirectoryKey(terminalID: id, path: path)
        pendingDirectories.remove(key)
        browseFailures[key] = message
        // Same move as above, and it is the whole reason it is done only for a request that is
        // actually outstanding: a folder that fails to open later must not land this on the
        // home listing's entry as well.
        let unresolved = RemoteDirectoryKey(terminalID: id, path: nil)
        if pendingDirectories.remove(unresolved) != nil {
            browseFailures[unresolved] = message
        }
    }

    private func apply(fileContents id: UUID, path: String, kind: RemoteFileKind, offset: Int, totalBytes: Int, data: Data, isLast: Bool) {
        guard var preview = filePreview, preview.terminalID == id, preview.path == path else {
            return
        }
        preview.kind = kind
        // Pieces are joined before they are decoded, because a cut can fall inside a
        // character, see ``TerminalEvent/fileContents``. Past the cap they are dropped
        // instead, so a Mac that one day sends more than it promised cannot grow this phone's
        // memory by the size of a file; the size on disk is still what says it was cut short.
        if offset + data.count <= Self.previewByteLimit(for: kind) {
            preview.data.append(data)
        }
        preview.totalBytes = totalBytes
        preview.isComplete = isLast
        filePreview = preview
    }

    private func apply(wroteFile id: UUID, path: String, totalBytes: Int) {
        // Matched on the path as well as the terminal, because the Mac names the file it wrote
        // and the panel may have moved on since: a save that lands after another file has been
        // opened must not put its contents under the second one's name.
        guard let write = writes[id], write.path == path else { return }
        writes.removeValue(forKey: id)
        saveFailures.removeValue(forKey: id)
        uploadFailures.removeValue(forKey: id)
        switch write.door {
        case .save:
            previewFile(path, sessionID: id)
        case .upload:
            endUpload(path, .written, sessionID: id)
            // **Unless a folder is being sent through this shell**, in which case this is one
            // file of many and the question belongs to the end of the run: two hundred files
            // would otherwise be two hundred listings of the same directory.
            if folderUploads[id]?.isRunning != true {
                listDirectory((path as NSString).deletingLastPathComponent, sessionID: id)
            }
        }
        finishFolderEntry(path: path, outcome: .done, sessionID: id)
        let written = path.split(separator: "/").last.map(String.init) ?? path
        append(note: String(localized: "Wrote \(written) (\(totalBytes.formatted(.byteCount(style: .file))))"))
    }

    private func apply(writeFailure id: UUID, path: String, message: String) {
        guard let write = writes[id], write.path == path else { return }
        writes.removeValue(forKey: id)
        switch write.door {
        case .save: saveFailures[id] = message
        case .upload:
            endUpload(path, .failed(message), sessionID: id)
            // **Not filed as the shell's upload failure while a folder is running.** That
            // sentence is drawn over the folder as a whole, and one unreadable file inside a
            // folder is not a failure of the folder: it is one entry's outcome, which is where
            // it goes instead, and the run carries on to the next one.
            if folderUploads[id]?.isRunning != true { uploadFailures[id] = message }
        }
        finishFolderEntry(path: path, outcome: .failed(message), sessionID: id)
        append(note: String(localized: "Terminal: \(message)"))
    }

    private func apply(fileOperationDone id: UUID, path: String, note: String) {
        guard let change = changes[id], change.path == path else { return }
        changes.removeValue(forKey: id)
        changeFailures.removeValue(forKey: id)
        finish(change, sessionID: id)
        finishFolderEntry(path: path, outcome: .done, sessionID: id)
        append(note: String(localized: "Terminal: \(note)"))
    }

    private func apply(fileOperationFailure id: UUID, path: String, message: String) {
        guard let change = changes[id], change.path == path else { return }
        changes.removeValue(forKey: id)
        changeFailures[id] = message
        finishFolderEntry(path: path, outcome: .failed(message), sessionID: id)
        // A rename that did not land may still have been the one that emptied a folder, and a
        // delete that did not land certainly was not. Re-asking is cheap and is the only way to
        // know which: nothing here can tell what the disk looks like now.
        if case .delete = change.operation {
            listDirectory((path as NSString).deletingLastPathComponent, sessionID: id)
        }
    }
}
