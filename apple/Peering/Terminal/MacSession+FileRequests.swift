import Foundation
import PeeringKit
import RemoteCore

/// The one place the Mac's answer to a write or a change is acted on. ``RemoteFileRequests`` decides what the answer changes and what follows from it; this writes the change back and does what follows.
extension MacSession {
    func handle(fileAnswer answer: RemoteFileRequests.Answer, through id: UUID) {
        var requests = RemoteFileRequests(
            writes: writes, saveFailures: saveFailures, uploadFailures: uploadFailures,
            changes: changes, changeFailures: changeFailures
        )
        let effects = requests.handle(answer, through: id, folderIsRunning: folderUploads[id]?.isRunning == true)
        adopt(requests)
        for effect in effects { perform(effect, through: id) }
    }

    /// Before any effect is performed: reading a saved file back and following a change look the slots up.
    private func adopt(_ requests: RemoteFileRequests) {
        if requests.writes != writes { writes = requests.writes }
        if requests.saveFailures != saveFailures { saveFailures = requests.saveFailures }
        if requests.uploadFailures != uploadFailures { uploadFailures = requests.uploadFailures }
        if requests.changes != changes { changes = requests.changes }
        if requests.changeFailures != changeFailures { changeFailures = requests.changeFailures }
    }

    private func perform(_ effect: RemoteFileRequests.Effect, through id: UUID) {
        switch effect {
        case .readBack(let path): previewFile(path, sessionID: id)
        case .endUpload(let path, let outcome): endUpload(path, outcome, sessionID: id)
        case .list(let folder): listDirectory(folder, sessionID: id)
        case .finishFolderEntry(let path, let outcome): finishFolderEntry(path: path, outcome: outcome, sessionID: id)
        case .finishChange(let change): finish(change, sessionID: id)
        case .note(.wrote(let name, let bytes)):
            append(note: String(localized: "Wrote \(name) (\(bytes.formatted(.byteCount(style: .file))))"))
        case .note(.said(let sentence)):
            append(note: String(localized: "Terminal: \(sentence)"))
        }
    }
}
