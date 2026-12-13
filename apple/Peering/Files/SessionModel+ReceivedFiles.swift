import Foundation
import PeeringKit
import RemoteCore

/// A file someone on the Mac sent: shown, then fetched only once the person says Save, with the downloads the Files screen makes.
extension SessionModel {
    /// Read from the download the phone already tracks for the session's browser.
    var receivedFileStage: ReceivedFileStage {
        let browser = browserID
        return ReceivedFileStage(
            accepted: receivedFiles.isCurrentAccepted,
            finished: browser.flatMap { finishedDownload(sessionID: $0) } != nil,
            failure: browser.flatMap { downloadFailure(sessionID: $0) },
            progress: browser.flatMap { downloadProgress(sessionID: $0) }
        )
    }

    /// The finished file, for the share sheet; only once this offer was saved.
    var receivedFileToShare: URL? {
        guard receivedFiles.isCurrentAccepted, let browser = browserID else { return nil }
        return finishedDownload(sessionID: browser)
    }

    func receiveFile(_ offer: FileOffer) {
        Analytics.featureUsed(.receivedFileOffered)
        receivedFiles.receive(offer)
    }

    /// A folder arrives as the Mac's zip of it, as from the Files screen.
    func saveReceivedFile(_ offer: FileOffer) {
        guard let browser = browserID, receivedFiles.accept(offer.id) else { return }
        Analytics.featureUsed(.receivedFileSaved)
        clearTransferFailures(sessionID: browser)
        if offer.isFolder {
            downloadFolder(offer.path, sessionID: browser)
        } else {
            downloadFile(offer.path, sessionID: browser)
        }
    }

    func declineReceivedFile(_ offer: FileOffer) {
        Analytics.featureUsed(.receivedFileDeclined)
        if receivedFiles.isCurrentAccepted, let browser = browserID { cancelDownload(sessionID: browser) }
        receivedFiles.dismiss(offer.id)
    }

    /// The share sheet closed, or the download failed and the person gave up: the next offer, if any, takes its place.
    func finishReceivedFile(_ offer: FileOffer) {
        if let browser = browserID {
            clearFinishedDownload(sessionID: browser)
            clearTransferFailures(sessionID: browser)
        }
        receivedFiles.dismiss(offer.id)
    }
}
