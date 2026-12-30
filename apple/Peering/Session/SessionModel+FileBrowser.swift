import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import UIKit
import WidgetKit
import os

extension SessionModel {
    // MARK: - The active Mac's file browser

    var browserID: UUID? { activeSession?.browserID }

    var canSearchFiles: Bool { activeSession?.wire?.serverHello?.searchesFiles == true }

    var fileSearchQuery: String? { activeSession?.fileSearch?.query }

    func searchFiles(_ query: String) {
        guard canSearchFiles, query.count >= 2, let session = activeSession else { return }
        // Opened again each time: the Mac drops a phone's oldest scope when it redials often.
        session.openFileScope()
        session.wire?.sendTerminal(.searchFiles(sessionID: session.browserID, query: query))
    }

    func openFileScope() { activeSession?.openFileScope() }

    var browserPath: String? {
        guard let session = activeSession else { return nil }
        return session.browsingPath(for: session.browserID)
    }

    func setBrowserPath(_ path: String?) {
        guard let session = activeSession else { return }
        session.setBrowsingPath(path, for: session.browserID)
        if let path, let hostID = session.hostID { FolderMemory().remember(path, forHostID: hostID) }
    }

    var rememberedFilesFolder: String? {
        activeSession?.hostID.flatMap { FolderMemory().folder(forHostID: $0) }
    }

    func forgetFilesFolder() {
        if let hostID = activeSession?.hostID { FolderMemory().forget(forHostID: hostID) }
    }

    func browsingPath(for id: UUID) -> String? { activeSession?.browsingPath(for: id) }

    func setBrowsingPath(_ path: String?, for id: UUID) {
        activeSession?.setBrowsingPath(path, for: id)
    }

    func listDirectory(_ path: String?, sessionID id: UUID) {
        activeSession?.listDirectory(path, sessionID: id)
    }

    func waitingHint(_ path: String?, sessionID id: UUID) -> String? { activeSession?.waitingHint(path, sessionID: id) }

    func previewFile(_ path: String, sessionID id: UUID) {
        Analytics.featureUsed(.filePreviewed)
        activeSession?.previewFile(path, sessionID: id)
    }

    func closePreview() { activeSession?.closePreview() }
    /// Returns the Mac it retained so the screen can release that one, not whichever is active when it leaves.
    func retainPreview() -> MacSession? {
        activeSession?.retainPreview()
        return activeSession
    }

    func saveFile(_ text: String, sessionID id: UUID) {
        Analytics.featureUsed(.fileSaved)
        activeSession?.saveFile(text, sessionID: id)
    }

    /// The chat screen's attachments go into the folder the agent works in, not whatever a browser is looking at.
    func uploadFile(_ url: URL, toFolder folder: String, sessionID id: UUID) {
        Analytics.featureUsed(.fileUpload)
        activeSession?.uploadFile(url, toFolder: folder, sessionID: id)
    }

    func uploadFile(_ url: URL, sessionID id: UUID) {
        activeSession?.uploadFile(url, sessionID: id)
    }

    func uploadItems(_ urls: [URL], sessionID id: UUID) {
        Analytics.featureUsed(.folderUpload)
        activeSession?.uploadItems(urls, sessionID: id)
    }

    func isUploading(sessionID id: UUID) -> Bool { activeSession?.isUploading(sessionID: id) ?? false }

    func cancelUpload(sessionID id: UUID) { activeSession?.cancelUpload(sessionID: id) }

    func folderProgress(sessionID id: UUID) -> String? {
        activeSession?.folderProgress(sessionID: id)
    }

    func createEntry(_ name: String, kind: RemoteEntryKind, in folder: String, sessionID id: UUID) {
        Analytics.featureUsed(.fileCreated)
        activeSession?.createEntry(name, kind: kind, in: folder, sessionID: id)
    }

    func renameEntry(_ entry: RemoteDirectoryEntry, to name: String, in folder: String, sessionID id: UUID) {
        Analytics.featureUsed(.fileRenamed)
        activeSession?.renameEntry(entry, to: name, in: folder, sessionID: id)
    }

    func deleteEntry(_ entry: RemoteDirectoryEntry, in folder: String, sessionID id: UUID) {
        Analytics.featureUsed(.fileDeleted)
        activeSession?.deleteEntry(entry, in: folder, sessionID: id)
    }

    func directory(_ path: String?, sessionID id: UUID) -> RemoteDirectory? {
        activeSession?.directory(path, sessionID: id)
    }

    func isLoadingDirectory(_ path: String?, sessionID id: UUID) -> Bool {
        activeSession?.isLoadingDirectory(path, sessionID: id) ?? false
    }

    func browseFailure(_ path: String?, sessionID id: UUID) -> String? {
        activeSession?.browseFailure(path, sessionID: id)
    }

    func isChangingFile(sessionID id: UUID) -> Bool {
        activeSession?.isChangingFile(sessionID: id) ?? false
    }

    func changeFailure(sessionID id: UUID) -> String? { activeSession?.changeFailure(sessionID: id) }

    func isWritingFile(sessionID id: UUID) -> Bool {
        activeSession?.isWritingFile(sessionID: id) ?? false
    }

    func saveFailure(sessionID id: UUID) -> String? { activeSession?.saveFailure(sessionID: id) }

    func uploadFailure(sessionID id: UUID) -> String? { activeSession?.uploadFailure(sessionID: id) }

    func uploadOutcome(_ path: String, sessionID id: UUID) -> FileUploadOutcomes.Outcome? {
        activeSession?.uploadOutcome(path, sessionID: id)
    }

    func clearTransferFailures(sessionID id: UUID) { activeSession?.clearTransferFailures(sessionID: id) }

    func uploadItems(_ urls: [URL], toFolder folder: String, sessionID id: UUID) {
        activeSession?.uploadItems(urls, toFolder: folder, sessionID: id)
    }

    func downloadFile(_ path: String, sessionID id: UUID, playsInline: Bool = false) {
        activeSession?.downloadFile(path, sessionID: id, playsInline: playsInline)
    }

    func finishedVideo(_ path: String, sessionID id: UUID) -> URL? { activeSession?.finishedVideo(path, sessionID: id) }

    func downloadFolder(_ path: String, sessionID id: UUID) { activeSession?.downloadFolder(path, sessionID: id) }

    func cancelDownload(sessionID id: UUID) { activeSession?.cancelDownload(sessionID: id) }

    func downloadProgress(sessionID id: UUID) -> String? { activeSession?.downloadProgress(sessionID: id) }

    func downloadFailure(sessionID id: UUID) -> String? { activeSession?.downloadFailure(sessionID: id) }

    func finishedDownload(sessionID id: UUID) -> URL? { activeSession?.finishedDownload(sessionID: id) }

    func clearFinishedDownload(sessionID id: UUID) { activeSession?.clearFinishedDownload(sessionID: id) }
}
