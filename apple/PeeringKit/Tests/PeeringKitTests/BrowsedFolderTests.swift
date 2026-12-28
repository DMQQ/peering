import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The folder one browser screen is on")
struct BrowsedFolderTests {
    private func settled(asked: String? = nil, lastLeft: String? = nil, remembered: String? = nil) -> BrowsedFolder {
        var place = BrowsedFolder()
        place.settle(asked: asked, lastLeft: lastLeft, remembered: remembered)
        return place
    }

    @Test("A screen asked for a folder starts there, wherever the browser was last left")
    func askedFolderWins() {
        let place = settled(asked: "/Users/alex/Desktop", lastLeft: "/Users/alex/Projects", remembered: "/Users/alex/Music")
        #expect(place.folder == "/Users/alex/Desktop")
        #expect(place.restoredFolder == nil)
    }

    @Test("A screen asked for nothing starts where the browser was last left")
    func lastLeftBeatsMemory() {
        let place = settled(lastLeft: "/Users/alex/Projects", remembered: "/Users/alex/Music")
        #expect(place.folder == "/Users/alex/Projects")
        #expect(place.restoredFolder == nil)
    }

    @Test("With nothing browsed yet it starts on the remembered folder and says it was restored")
    func remembersAndSaysSo() {
        let place = settled(remembered: "/Users/alex/Music")
        #expect(place.folder == "/Users/alex/Music")
        #expect(place.restoredFolder == "/Users/alex/Music")
    }

    @Test("With nothing to go on it waits for the Mac to name its home folder")
    func waitsForHome() {
        var place = settled()
        #expect(place.folder == nil)
        place.adopt(home: "/Users/alex")
        #expect(place.folder == "/Users/alex")
        #expect(place.restoredFolder == nil)
    }

    @Test("A browser opened above another moves only itself, so each one's actions go to the folder it shows")
    func aSecondBrowserDoesNotMoveTheFirst() {
        let under = settled(lastLeft: "/Users/alex/Documents")
        var above = settled(lastLeft: "/Users/alex/Documents")
        above.open("/Users/alex/Downloads")
        #expect(above.folder == "/Users/alex/Downloads")
        #expect(under.folder == "/Users/alex/Documents")
    }

    @Test("The folder the Mac's browser was last left on does not move a screen that is already on one")
    func theSharedPlaceIsNotAdoptedOnceSettled() {
        var under = settled(lastLeft: "/Users/alex/Documents")
        under.adopt(home: "/Users/alex/Downloads")
        #expect(under.folder == "/Users/alex/Documents")
    }

    @Test("Settling again, as a reconnect does, leaves the screen where the person took it")
    func settlesOnce() {
        var place = settled(lastLeft: "/Users/alex/Documents")
        place.open("/Users/alex/Documents/Taxes")
        place.settle(asked: nil, lastLeft: "/Users/alex/Downloads", remembered: "/Users/alex/Music")
        #expect(place.folder == "/Users/alex/Documents/Taxes")
    }

    @Test("Opening another folder leaves the restored one behind")
    func openingEndsTheRestore() {
        var place = settled(remembered: "/Users/alex/Music")
        place.open("/Users/alex/Music/Live")
        #expect(place.folder == "/Users/alex/Music/Live")
        #expect(place.restoredFolder == nil)
    }

    @Test("A restored folder that cannot be read falls back to waiting for the home folder")
    func fallsBackToHome() {
        var place = settled(remembered: "/Users/alex/Gone")
        place.fallBackToHome()
        #expect(place.folder == nil)
        #expect(place.restoredFolder == nil)
        place.adopt(home: "/Users/alex")
        #expect(place.folder == "/Users/alex")
    }

    @Test("Renaming the folder a browser is on, from another browser, moves it to the new name")
    func followsARenameOfItsOwnFolder() {
        var place = settled(asked: "/Users/alex/Projects")
        let moved = place.follow(.rename(path: "/Users/alex/Projects", to: "Work"))
        #expect(moved)
        #expect(place.folder == "/Users/alex/Work")
    }

    @Test("A browser deeper inside a renamed folder keeps its place under the new name")
    func followsARenameAboveIt() {
        var place = settled(asked: "/Users/alex/Projects/app/Sources")
        place.follow(.rename(path: "/Users/alex/Projects", to: "Work"))
        #expect(place.folder == "/Users/alex/Work/app/Sources")
    }

    @Test("Deleting the folder a browser is in, or one above it, moves it to the nearest folder left standing")
    func fallsBackToTheSurvivingParent() {
        var onIt = settled(asked: "/Users/alex/Projects")
        var below = settled(asked: "/Users/alex/Projects/app/Sources")
        let movedOnIt = onIt.follow(.delete(path: "/Users/alex/Projects"))
        let movedBelow = below.follow(.delete(path: "/Users/alex/Projects"))
        #expect(movedOnIt)
        #expect(movedBelow)
        #expect(onIt.folder == "/Users/alex")
        #expect(below.folder == "/Users/alex")
    }

    @Test("A change beside or below the folder on screen leaves the browser where it is", arguments: [
        RemoteFileOperation.rename(path: "/Users/alex/Projects", to: "Work"),
        .delete(path: "/Users/alex/Projects"),
        .rename(path: "/Users/alex/Projects2/app", to: "site"),
        .delete(path: "/Users/alex/Projects2/app"),
        .create(path: "/Users/alex/Projects2/notes", kind: .folder),
    ])
    func staysPutForAChangeElsewhere(change: RemoteFileOperation) {
        var place = settled(asked: "/Users/alex/Projects2")
        let moved = place.follow(change)
        #expect(!moved)
        #expect(place.folder == "/Users/alex/Projects2")
    }

    @Test("A browser still waiting for the home folder has nowhere to be moved from")
    func nothingToFollowBeforeItSettles() {
        var place = settled()
        let moved = place.follow(.delete(path: "/Users/alex/Projects"))
        #expect(!moved)
        #expect(place.folder == nil)
    }
}
