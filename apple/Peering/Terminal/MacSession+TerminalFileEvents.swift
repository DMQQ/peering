import Foundation
import PeeringKit
import RemoteCore

/// The Mac's answers about files, each handed to what files it. The shell events are ``apply(terminal:)``'s.
extension MacSession {
    func apply(terminalFile event: TerminalEvent) {
        switch event {
        case .fileMatches(_, let query, let matches):
            fileSearch = (query, matches)
        case .directory(let id, let path, let entries, let truncated):
            logListing(path, through: id, outcome: "listed with \(entries.count) entries")
            directories[RemoteDirectoryKey(terminalID: id, path: path)] = RemoteDirectory(entries: entries, isTruncated: truncated)
            browse { $0.listed(path, through: id) }
        case .browseFailure(let id, let path, let message):
            logListing(path, through: id, outcome: "refused")
            browse { $0.failed(path, through: id, saying: message) }
        case .fileRange(let id, let path, let offset, let totalBytes, let data, let md5):
            apply(fileRange: id, path: path, offset: offset, totalBytes: totalBytes, data: data, md5: md5)
        case .archiveReady(let id, let folder, let archivePath, _):
            apply(archiveReady: id, folder: folder, archivePath: archivePath)
        case .transferFailure(let id, let path, let message):
            apply(transferFailure: id, path: path, message: message)
        case .fileContents(let id, let path, let kind, let offset, let totalBytes, let data, let isLast):
            apply(fileContents: id, path: path, kind: kind, offset: offset, totalBytes: totalBytes, data: data, isLast: isLast)
        case .wroteFile, .writeFailure, .fileOperationDone, .fileOperationFailure:
            if let (id, answer) = RemoteFileRequests.Answer.read(event) { handle(fileAnswer: answer, through: id) }
        case .agents, .snapshot, .created, .renamed, .output, .attention, .commandFinished, .exited, .closed, .failed:
            break
        }
    }

    /// ``RemoteBrowseLedger`` decides what an answer settles; this writes back only what it changed.
    private func browse(_ change: (inout RemoteBrowseLedger) -> Void) {
        var ledger = RemoteBrowseLedger(pending: pendingDirectories, failures: browseFailures, paths: browsingPaths)
        change(&ledger)
        if ledger.pending != pendingDirectories { pendingDirectories = ledger.pending }
        if ledger.failures != browseFailures { browseFailures = ledger.failures }
        if ledger.paths != browsingPaths { browsingPaths = ledger.paths }
    }

    private func apply(fileContents id: UUID, path: String, kind: RemoteFileKind, offset: Int, totalBytes: Int, data: Data, isLast: Bool) {
        guard var preview = filePreview, preview.terminalID == id, preview.path == path else {
            return
        }
        preview.kind = kind
        // Pieces are joined before they are decoded, because a cut can fall inside a character, see ``TerminalEvent/fileContents``.
        if RemoteFilePreviewLimit.keeps(pieceAt: offset, count: data.count, of: kind) {
            preview.data.append(data)
        }
        preview.totalBytes = totalBytes
        preview.isComplete = isLast
        filePreview = preview
    }
}
