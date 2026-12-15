import PeeringKit
import Foundation

/// A file or folder moving between this phone and the Mac, as the toast over the app shows it.
struct TransferToastState: Equatable {
    let text: String
    /// The shell or browser the transfer belongs to, which is what stopping it is asked by.
    let sessionID: UUID
    let isDownload: Bool
}

extension MacSession {
    /// The transfer to show, wherever it started: the Files browser or a terminal's own browser.
    var activeTransfer: TransferToastState? {
        for id in downloads.keys {
            if let text = downloadProgress(sessionID: id) {
                return TransferToastState(text: text, sessionID: id, isDownload: true)
            }
        }
        let uploading = Set(writes.filter { $0.value.door == .upload }.keys).union(folderUploads.filter { $0.value.isRunning }.keys)
        for id in uploading {
            if let text = folderProgress(sessionID: id) {
                return TransferToastState(text: text, sessionID: id, isDownload: false)
            }
        }
        return nil
    }
}

extension SessionModel {
    var transferToast: TransferToastState? { activeSession?.activeTransfer }
}
