import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Values the phone keeps come back as they were saved, in the shape an existing build reads")
struct StoredAppValuesTests {
    private let temporary = TemporaryDefaults()
    private let chat = UUID()
    private let file = AgentChangedFile(path: "Sources/App.swift", kind: .modified, added: 3, removed: 1, diff: "+a")

    @Test func reviewMarksComeBack() throws {
        let defaults = temporary.make()
        var marks = AgentReviewMarks()
        marks.setReviewed(true, file, in: chat)

        try marks.save(to: defaults)

        let loaded = AgentReviewMarks.load(from: defaults)
        #expect(loaded == marks)
        #expect(loaded.isReviewed(file, in: chat))
    }

    @Test func reviewMarksWrittenByAnExistingBuildLoad() {
        let defaults = temporary.make()
        let json = #"{"marks":{"\#(chat.uuidString)":{"Sources/App.swift":"\#(AgentReviewFingerprint.of(file))"}}}"#
        defaults.set(Data(json.utf8), forKey: "Peering.agentReviewMarks")

        #expect(AgentReviewMarks.load(from: defaults).isReviewed(file, in: chat))
    }

    @Test func noReviewMarksStoredIsAFreshSet() {
        #expect(AgentReviewMarks.load(from: temporary.make()) == AgentReviewMarks())
    }

    @Test func theReviewFilterComesBack() throws {
        let defaults = temporary.make()
        var filter = AgentReviewFilter()
        filter.showsUntracked = false
        filter.kinds = [.modified]

        try filter.save(to: defaults)

        #expect(AgentReviewFilter.load(from: defaults) == filter)
    }

    @Test func aReviewFilterFromBeforeItsLaterFieldsLoads() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"hidesHiddenFolders":false,"kinds":["added","deleted"]}"#.utf8), forKey: "Peering.agentReviewFilter")

        var expected = AgentReviewFilter()
        expected.hidesHiddenFolders = false
        expected.kinds = [.added, .deleted]
        #expect(AgentReviewFilter.load(from: defaults) == expected)
    }

    @Test func theReviewPromptTallyComesBack() {
        let defaults = temporary.make()
        var tally = ReviewPromptPolicy.Tally()
        tally.record(sessionDuration: ReviewPromptPolicy.minimumSessionDuration)
        tally.lastAskedAt = Date(timeIntervalSinceReferenceDate: 700_000_000)

        tally.save(to: defaults)

        #expect(ReviewPromptPolicy.Tally.load(from: defaults) == tally)
    }

    @Test func aTallyWrittenByAnExistingBuildLoads() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"qualifyingSessions":2,"lastAskedAt":700000000}"#.utf8), forKey: PreferenceKeys.reviewPromptTally)

        let tally = ReviewPromptPolicy.Tally.load(from: defaults)

        #expect(tally.qualifyingSessions == 2)
        #expect(tally.lastAskedAt == Date(timeIntervalSinceReferenceDate: 700_000_000))
    }

    @Test func theDockLayoutIsSavedAsTheTextTheDockReads() throws {
        let defaults = temporary.make()
        var layout = DockLayout()
        layout.reorder(["escape", "keys"])
        layout.setShown(false, "keys")
        layout.togglePin(DockLayout.PinnedApp(bundleIdentifier: "com.apple.Safari", title: "Safari"), host: "mac-a")

        layout.save(to: defaults)

        let stored = try #require(defaults.string(forKey: DockLayout.storageKey))
        #expect(DockLayout(stored: stored) == layout)
        #expect(try JSONDecoder().decode(DockLayout.self, from: Data(stored.utf8)) == layout)
    }

    @Test func resettingTheDockLeavesNothingStored() {
        let defaults = temporary.make()
        var layout = DockLayout()
        layout.showsAppActions = false
        layout.save(to: defaults)

        DockLayout.reset(in: defaults)

        #expect(defaults.object(forKey: DockLayout.storageKey) == nil)
        #expect(defaults.object(forKey: DockLayout.storageKey + ".unreadable") == nil)
    }

    @Test func theEmptyTextAnEarlierResetLeftIsNotKeptAsideByTheNextSave() {
        let defaults = temporary.make()
        defaults.set("", forKey: DockLayout.storageKey)
        var layout = DockLayout()
        layout.showsAppActions = false

        layout.save(to: defaults)

        #expect(defaults.object(forKey: DockLayout.storageKey + ".unreadable") == nil)
        #expect(DockLayout(stored: defaults.string(forKey: DockLayout.storageKey) ?? "") == layout)
    }
}
