import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What the Mac's answers leave in the chat folder picker")
struct AgentPickerStateTests {
    private func folder(_ name: String) -> RemoteDirectoryEntry {
        RemoteDirectoryEntry(name: name, isDirectory: true, isSymlink: false, size: 0, permissions: "drwxr-xr-x", modified: nil)
    }

    @Test("the first folder listed is where the picker started, which is as far up as it goes")
    func theFirstListingIsTheStart() {
        var picker = AgentPickerState(isLoading: true)
        picker.show([folder("Documents"), folder("Projects")], at: "/Users/demo")

        #expect(picker.path == "/Users/demo")
        #expect(picker.startPath == "/Users/demo")
        #expect(picker.entries == [folder("Documents"), folder("Projects")])
        #expect(!picker.isLoading)
    }

    @Test("a folder listed later is shown from the same start")
    func aLaterListingKeepsTheStart() {
        var picker = AgentPickerState()
        picker.show([folder("Projects")], at: "/Users/demo")
        picker.show([folder("app")], at: "/Users/demo/Projects")

        #expect(picker.path == "/Users/demo/Projects")
        #expect(picker.startPath == "/Users/demo")
        #expect(picker.entries == [folder("app")])
    }

    @Test("a listing ends the waiting, and takes the note about it and the last failure away")
    func aListingClearsTheNoteAndTheFailure() {
        var picker = AgentPickerState(path: "/Users/demo", startPath: "/Users/demo", isLoading: true, failure: "No such folder")
        picker.wait(saying: "Waiting for permission on the Mac")
        picker.show([], at: "/Users/demo/Projects")

        #expect(!picker.isLoading)
        #expect(picker.failure == nil)
        #expect(picker.waitingNote == nil)
        #expect(picker.entries.isEmpty)
    }

    @Test("the Mac saying why it is slow adds only its note: the request is still out and the folder shown stays")
    func waitingAddsOnlyTheNote() {
        var picker = AgentPickerState(path: "/Users/demo", startPath: "/Users/demo", entries: [folder("Projects")], isLoading: true)
        picker.wait(saying: "Waiting for permission on the Mac")

        #expect(picker.waitingNote == "Waiting for permission on the Mac")
        #expect(picker.isLoading)
        #expect(picker.path == "/Users/demo")
        #expect(picker.entries == [folder("Projects")])
    }

    @Test("a folder that would not open ends the waiting and says why, over the folder still shown")
    func aFailureIsSaidOverTheFolderShown() {
        var picker = AgentPickerState(path: "/Users/demo", startPath: "/Users/demo", entries: [folder("Projects")], isLoading: true)
        picker.wait(saying: "Waiting for permission on the Mac")
        picker.fail(saying: "No such folder")

        #expect(picker.failure == "No such folder")
        #expect(!picker.isLoading)
        #expect(picker.waitingNote == nil)
        #expect(picker.path == "/Users/demo")
        #expect(picker.entries == [folder("Projects")])
    }
}
