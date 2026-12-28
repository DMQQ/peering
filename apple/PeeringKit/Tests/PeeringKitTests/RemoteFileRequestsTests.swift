import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What the Mac's answer to a write or a change leaves to be done")
struct RemoteFileRequestsTests {
    private typealias Effect = RemoteFileRequests.Effect

    private let shell = UUID()

    private func saving(_ path: String) -> RemoteFileRequests {
        RemoteFileRequests(
            writes: [shell: RemoteFileWrite(door: .save, path: path)],
            saveFailures: [shell: "old save"], uploadFailures: [shell: "old upload"]
        )
    }

    private func uploading(_ path: String) -> RemoteFileRequests {
        RemoteFileRequests(writes: [shell: RemoteFileWrite(door: .upload, path: path)])
    }

    private func changing(_ operation: RemoteFileOperation, at path: String) -> RemoteFileRequests {
        RemoteFileRequests(
            changes: [shell: RemoteFileChange(operation: operation, path: path)], changeFailures: [shell: "old change"]
        )
    }

    @Test("a saved file frees the slot, clears both failures, is read back and noted by name and size")
    func aSavedFileIsReadBack() {
        var requests = saving("/work/notes.txt")

        let effects = requests.handle(.wrote(path: "/work/notes.txt", totalBytes: 512), through: shell, folderIsRunning: false)

        #expect(requests == RemoteFileRequests())
        #expect(effects == [
            .readBack(path: "/work/notes.txt"),
            .finishFolderEntry(path: "/work/notes.txt", .done),
            .note(.wrote(name: "notes.txt", bytes: 512)),
        ])
    }

    @Test("an uploaded file ends its upload as written and asks for its folder again")
    func anUploadedFileListsItsFolder() {
        var requests = uploading("/work/photo.png")

        let effects = requests.handle(.wrote(path: "/work/photo.png", totalBytes: 9), through: shell, folderIsRunning: false)

        #expect(requests.writes.isEmpty)
        #expect(effects == [
            .endUpload(path: "/work/photo.png", .written),
            .list(folder: "/work"),
            .finishFolderEntry(path: "/work/photo.png", .done),
            .note(.wrote(name: "photo.png", bytes: 9)),
        ])
    }

    @Test("one file of a folder being sent does not ask for the folder again")
    func aFileOfAFolderRunDoesNotList() {
        var requests = uploading("/work/site/index.html")

        let effects = requests.handle(.wrote(path: "/work/site/index.html", totalBytes: 9), through: shell, folderIsRunning: true)

        #expect(!effects.contains(.list(folder: "/work/site")))
        #expect(effects.contains(.finishFolderEntry(path: "/work/site/index.html", .done)))
    }

    @Test("an answer naming another file than the one in the air, or another shell, changes nothing")
    func anAnswerForAnotherWriteIsIgnored() {
        var requests = saving("/work/notes.txt")
        let before = requests

        let otherPath = requests.handle(.wrote(path: "/work/other.txt", totalBytes: 1), through: shell, folderIsRunning: false)
        let otherShell = requests.handle(.writeFailed(path: "/work/notes.txt", message: "full"), through: UUID(), folderIsRunning: false)

        #expect(otherPath.isEmpty)
        #expect(otherShell.isEmpty)
        #expect(requests == before)
    }

    @Test("a failed save is filed as the save's failure and leaves the upload's alone")
    func aFailedSaveIsFiledUnderSaves() {
        var requests = saving("/work/notes.txt")

        let effects = requests.handle(.writeFailed(path: "/work/notes.txt", message: "Disk full"), through: shell, folderIsRunning: false)

        #expect(requests.writes.isEmpty)
        #expect(requests.saveFailures == [shell: "Disk full"])
        #expect(requests.uploadFailures == [shell: "old upload"])
        #expect(effects == [.finishFolderEntry(path: "/work/notes.txt", .failed("Disk full")), .note(.said("Disk full"))])
    }

    @Test("a failed upload ends its upload as failed and is filed as the shell's upload failure")
    func aFailedUploadIsFiledUnderUploads() {
        var requests = uploading("/work/photo.png")

        let effects = requests.handle(.writeFailed(path: "/work/photo.png", message: "Denied"), through: shell, folderIsRunning: false)

        #expect(requests.uploadFailures == [shell: "Denied"])
        #expect(effects == [
            .endUpload(path: "/work/photo.png", .failed("Denied")),
            .finishFolderEntry(path: "/work/photo.png", .failed("Denied")),
            .note(.said("Denied")),
        ])
    }

    @Test("one unreadable file of a folder being sent is that entry's outcome, not the shell's upload failure")
    func aFailedFileOfAFolderRunIsNotTheShellsFailure() {
        var requests = uploading("/work/site/index.html")

        let effects = requests.handle(.writeFailed(path: "/work/site/index.html", message: "Denied"), through: shell, folderIsRunning: true)

        #expect(requests.uploadFailures.isEmpty)
        #expect(effects.contains(.finishFolderEntry(path: "/work/site/index.html", .failed("Denied"))))
    }

    @Test("a change that landed frees the slot, clears its failure and is handed on to be followed")
    func aChangeThatLandedIsHandedOn() {
        var requests = changing(.rename(path: "/work/a", to: "b"), at: "/work/a")
        let change = RemoteFileChange(operation: .rename(path: "/work/a", to: "b"), path: "/work/a")

        let effects = requests.handle(.changed(path: "/work/a", note: "Renamed a"), through: shell, folderIsRunning: false)

        #expect(requests == RemoteFileRequests())
        #expect(effects == [.finishChange(change), .finishFolderEntry(path: "/work/a", .done), .note(.said("Renamed a"))])
    }

    @Test("a delete that did not land says why and asks for the folder again, since only the disk knows what is left")
    func aFailedDeleteListsItsFolder() {
        var requests = changing(.delete(path: "/work/old"), at: "/work/old")

        let effects = requests.handle(.changeFailed(path: "/work/old", message: "Busy"), through: shell, folderIsRunning: false)

        #expect(requests.changes.isEmpty)
        #expect(requests.changeFailures == [shell: "Busy"])
        #expect(effects == [.finishFolderEntry(path: "/work/old", .failed("Busy")), .list(folder: "/work")])
    }

    @Test("a rename or a new entry that did not land says why and asks for nothing")
    func aFailedRenameDoesNotList() {
        var renaming = changing(.rename(path: "/work/a", to: "b"), at: "/work/a")
        var creating = changing(.create(path: "/work/new", kind: .folder), at: "/work/new")

        let renamed = renaming.handle(.changeFailed(path: "/work/a", message: "Exists"), through: shell, folderIsRunning: false)
        let created = creating.handle(.changeFailed(path: "/work/new", message: "Exists"), through: shell, folderIsRunning: false)

        #expect(renamed == [.finishFolderEntry(path: "/work/a", .failed("Exists"))])
        #expect(created == [.finishFolderEntry(path: "/work/new", .failed("Exists"))])
    }

    @Test("an answer naming another path than the change in the air changes nothing")
    func anAnswerForAnotherChangeIsIgnored() {
        var requests = changing(.delete(path: "/work/old"), at: "/work/old")
        let before = requests

        let done = requests.handle(.changed(path: "/work/other", note: "Deleted other"), through: shell, folderIsRunning: false)
        let failed = requests.handle(.changeFailed(path: "/work/other", message: "Busy"), through: shell, folderIsRunning: false)

        #expect(done.isEmpty)
        #expect(failed.isEmpty)
        #expect(requests == before)
    }

    @Test("each of the Mac's four answers is read off the wire with its shell, and nothing else is")
    func answersAreReadOffTheWire() {
        typealias Answer = RemoteFileRequests.Answer
        #expect(Answer.read(.wroteFile(sessionID: shell, path: "/a", totalBytes: 3))?.answer == .wrote(path: "/a", totalBytes: 3))
        #expect(Answer.read(.writeFailure(sessionID: shell, path: "/a", message: "full"))?.answer == .writeFailed(path: "/a", message: "full"))
        #expect(Answer.read(.fileOperationDone(sessionID: shell, path: "/a", note: "Deleted a"))?.answer == .changed(path: "/a", note: "Deleted a"))
        #expect(
            Answer.read(.fileOperationFailure(sessionID: shell, path: "/a", message: "busy"))?.answer
                == .changeFailed(path: "/a", message: "busy")
        )
        #expect(Answer.read(.wroteFile(sessionID: shell, path: "/a", totalBytes: 3))?.shell == shell)
        #expect(Answer.read(.closed(sessionID: shell)) == nil)
        #expect(Answer.read(.directory(sessionID: shell, path: "/a", entries: [], truncated: false)) == nil)
    }
}
