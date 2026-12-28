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
    /// The transfer to show, wherever it started: the Files browser or a terminal's own browser. `isForToast` leaves out a download something else on screen reports.
    func activeTransfer(where isForToast: (UUID) -> Bool) -> TransferToastState? {
        for id in downloads.keys where isForToast(id) {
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
    /// A file the Mac sent is fetched under its own card, which reports it while it can be seen: the toast over the top would say the same line twice.
    var transferToast: TransferToastState? {
        guard let session = activeSession else { return nil }
        let cardIsOnScreen = !receivedFiles.isCardCovered
        return session.activeTransfer {
            receivedFiles.inbox.toastReports(download: $0, browser: session.browserID, cardIsOnScreen: cardIsOnScreen)
        }
    }

    /// Cancel on the toast. A saved offer's download is ended through the offer, or its card would go on saying it was fetching.
    func cancelTransfer(_ transfer: TransferToastState) {
        if !transfer.isDownload {
            cancelUpload(sessionID: transfer.sessionID)
        } else if let offer = receivedFiles.inbox.offer(fetchedThrough: transfer.sessionID, browser: browserID) {
            declineReceivedFile(offer)
        } else {
            cancelDownload(sessionID: transfer.sessionID)
        }
    }
}
