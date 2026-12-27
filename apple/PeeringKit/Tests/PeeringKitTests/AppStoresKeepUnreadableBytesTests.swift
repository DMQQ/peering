import Foundation
import Network
import RemoteCore
import Testing

@testable import PeeringKit

/// Each store here used to read bytes it could not decode as "nothing stored" and write its next change over them.
@Suite("An app store shows nothing for bytes it could not read, leaves them, and keeps them aside on its next save")
struct AppStoresKeepUnreadableBytesTests {
    private let temporary = TemporaryDefaults()
    private let start = Date(timeIntervalSinceReferenceDate: 700_000_000)

    private func defaults(holding json: String, under key: String) -> (UserDefaults, Data) {
        let defaults = temporary.make()
        let bytes = Data(json.utf8)
        defaults.set(bytes, forKey: key)
        return (defaults, bytes)
    }

    private func isUnreadable<Value: Codable>(_: Value.Type, under key: String, in defaults: UserDefaults) -> Bool {
        if case .unreadable = DefaultsSlot<Value>(key: key, defaults: defaults).load() { return true }
        return false
    }

    private func isUntouched(_ bytes: Data, under key: String, in defaults: UserDefaults) -> Bool {
        defaults.data(forKey: key) == bytes && defaults.object(forKey: key + ".unreadable") == nil
    }

    @Test func anAgentLaunchRecorded() {
        let key = AgentHistory.key
        let (defaults, bytes) = defaults(holding: #"{"version":2,"launches":[{"agent":"claude","mac":"Studio"}]}"#, under: key)

        #expect(isUnreadable([AgentLaunch].self, under: key, in: defaults))
        #expect(AgentHistory.load(from: defaults).isEmpty)
        #expect(isUntouched(bytes, under: key, in: defaults))

        AgentHistory.record(agentID: "codex", macName: "Laptop", at: start, in: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentHistory.load(from: defaults).map(\.agentID) == ["codex"])
    }

    @Test func anAgentLaunchRestarted() {
        let key = AgentHistory.key
        let (defaults, bytes) = defaults(holding: #"[{"id":"A","agentID":"claude","date":"2026-12-01","macName":"Studio"}]"#, under: key)
        let entry = AgentLaunch(agentID: "claude", date: start, macName: "Studio")

        AgentHistory.restart(entry, macName: "Laptop", at: start + 60, in: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentHistory.load(from: defaults) == [AgentLaunch(id: entry.id, agentID: "claude", date: start + 60, macName: "Laptop")])
    }

    @Test func aShellAttachedToAHistoryThatCannotBeReadWritesNothing() {
        let key = AgentHistory.key
        let (defaults, bytes) = defaults(holding: #"[{"id":"A","agentID":"claude","da"#, under: key)

        AgentHistory.attach(terminalID: UUID(), toNewest: "claude", in: defaults)

        #expect(isUntouched(bytes, under: key, in: defaults))
    }

    @Test func theAgentHistoryCleared() {
        let key = AgentHistory.key
        let (defaults, bytes) = defaults(holding: #"{"version":2,"launches":[]}"#, under: key)

        AgentHistory.clear(in: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentHistory.load(from: defaults).isEmpty)
    }

    @Test func aFileMarkedReviewed() throws {
        let key = "Peering.agentReviewMarks"
        let (defaults, bytes) = defaults(holding: #"{"marks":[{"chat":"A","path":"App.swift","fingerprint":"f"}]}"#, under: key)
        let file = AgentChangedFile(path: "App.swift", kind: .modified, added: 1, removed: 0, diff: "+a")
        let chat = UUID()

        #expect(isUnreadable(AgentReviewMarks.self, under: key, in: defaults))
        var marks = AgentReviewMarks.load(from: defaults)
        #expect(marks == AgentReviewMarks())
        #expect(isUntouched(bytes, under: key, in: defaults))

        marks.setReviewed(true, file, in: chat)
        try marks.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentReviewMarks.load(from: defaults).isReviewed(file, in: chat))
    }

    @Test func theReviewFilterChanged() throws {
        let key = "Peering.agentReviewFilter"
        // A kind this build has never heard of fails the whole filter, not only that kind.
        let (defaults, bytes) = defaults(holding: #"{"showsUntracked":false,"kinds":["modified","renamed"]}"#, under: key)

        #expect(isUnreadable(AgentReviewFilter.self, under: key, in: defaults))
        var filter = AgentReviewFilter.load(from: defaults)
        #expect(filter == AgentReviewFilter())
        #expect(isUntouched(bytes, under: key, in: defaults))

        filter.onlyAgentEdited = true
        try filter.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentReviewFilter.load(from: defaults) == filter)
    }

    @Test func aSessionCountedTowardsTheReviewPrompt() {
        let key = PreferenceKeys.reviewPromptTally
        let (defaults, bytes) = defaults(holding: #"{"qualifyingSessions":"two"}"#, under: key)

        #expect(isUnreadable(ReviewPromptPolicy.Tally.self, under: key, in: defaults))
        var tally = ReviewPromptPolicy.Tally.load(from: defaults)
        #expect(tally == ReviewPromptPolicy.Tally())
        #expect(isUntouched(bytes, under: key, in: defaults))

        tally.record(sessionDuration: ReviewPromptPolicy.minimumSessionDuration)
        tally.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(ReviewPromptPolicy.Tally.load(from: defaults).qualifyingSessions == 1)
    }

    @Test func anAddressRememberedForAMac() {
        let key = "Peering.rememberedTailnetAddresses"
        let (defaults, bytes) = defaults(holding: #"{"mac-a":[{"address":"100.64.0.1","seenAt":700000000}]}"#, under: key)
        let book = RememberedAddressBook(key: key, defaults: defaults)

        #expect(isUnreadable([String: [String]].self, under: key, in: defaults))
        #expect(book.addresses(for: "mac-a").isEmpty)
        book.store([], for: "mac-a")
        #expect(isUntouched(bytes, under: key, in: defaults))

        book.store(["100.64.0.9"], for: "mac-b")

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(book.addresses(for: "mac-b") == ["100.64.0.9"])
    }

    @Test func theMacsFoundOnTheLocalNetworkSaved() {
        let key = "Peering.rememberedLANHosts"
        let (defaults, bytes) = defaults(holding: #"{"mac-a":{"name":"Studio","host":"192.168.1.20","port":51515,"interfaceCount":"two"}}"#, under: key)
        let found = DiscoveredHost(id: "mac-b", name: "Laptop", endpoint: .hostPort(host: "192.168.1.30", port: 51515), protocolVersion: 21, interfaceCount: 1)

        #expect(RememberedLANHosts.load(from: defaults).isEmpty)
        #expect(isUntouched(bytes, under: key, in: defaults))

        RememberedLANHosts.save(["mac-b": found], to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(RememberedLANHosts.load(from: defaults).keys.sorted() == ["mac-b"])
    }

    @Test func theDockChanged() {
        let key = DockLayout.storageKey
        // A later build's shortcut, without the key code this build needs.
        let text = #"{"order":["keys"],"hidden":[],"shortcuts":[{"id":"custom:1","label":"Shot","keys":["command","4"]}],"pinned":{},"showsAppActions":true}"#
        let defaults = temporary.make()
        defaults.set(text, forKey: key)

        if case .unreadable = DefaultsSlot<DockLayout>(key: key, defaults: defaults, storedAs: .jsonText).load() {} else {
            Issue.record("the stored text should be unreadable to this build")
        }
        var layout = DockLayout(stored: defaults.string(forKey: key) ?? "")
        #expect(layout == DockLayout())
        #expect(defaults.string(forKey: key) == text)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)

        layout.setShown(false, "keys")
        layout.save(to: defaults)

        #expect(defaults.string(forKey: key + ".unreadable") == text)
        #expect(DockLayout(stored: defaults.string(forKey: key) ?? "") == layout)
    }

    @Test func theDockReset() {
        let key = DockLayout.storageKey
        let text = #"{"version":2,"pages":[["keys","escape"]]}"#
        let defaults = temporary.make()
        defaults.set(text, forKey: key)

        DockLayout.reset(in: defaults)

        #expect(defaults.string(forKey: key + ".unreadable") == text)
        #expect(defaults.object(forKey: key) == nil)
    }
}
