import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

/// Each store here used to read bytes it could not decode as "nothing stored" and write its next change over them.
@Suite("A store's change does not erase bytes it could not read")
struct StoresKeepUnreadableBytesTests {
    private let temporary = TemporaryDefaults()

    private func defaults(holding json: String, under key: String) -> (UserDefaults, Data) {
        let defaults = temporary.make()
        let bytes = Data(json.utf8)
        defaults.set(bytes, forKey: key)
        return (defaults, bytes)
    }

    @Test func aSpendingCapSetForAMac() throws {
        let key = "Peering.agentSpendingCaps.mac"
        let (defaults, bytes) = defaults(holding: #"{"caps":[{"chat":"A","tokens":9000}]}"#, under: key)
        let store = AgentGuardStore(defaults: defaults, hostKey: "mac")
        let chat = UUID()

        try store.setCap(AgentSpendingCap(costUSD: 3), for: chat)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(store.caps() == [chat: AgentSpendingCap(costUSD: 3)])
    }

    @Test func theCapsOfChatsNoLongerListedDropped() throws {
        let key = "Peering.agentSpendingCaps"
        let (defaults, bytes) = defaults(holding: #"[{"chat":"A","costUSD":3}]"#, under: key)
        let store = AgentGuardStore(defaults: defaults)

        try store.keepCaps(only: [UUID()])

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(store.caps().isEmpty)
    }

    @Test func theLastActivitySaved() {
        let key = "Peering.lastActivity"
        let (defaults, bytes) = defaults(holding: #"{"kind":"routine","id":"A"}"#, under: key)
        let opened = LastActivity(kind: .chat, id: UUID(), hostID: "mac", title: "Fix login", openedAt: Date(timeIntervalSince1970: 1_000))

        LastActivity.clear(opened.id, from: defaults)
        #expect(defaults.data(forKey: key) == bytes)

        opened.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(LastActivity.load(from: defaults) == opened)
    }

    @Test func aFolderRecordedInTheHistory() {
        let key = AgentFolderHistory.key
        let (defaults, bytes) = defaults(holding: #"{"version":2,"entries":[{"path":"/Users/me/app"}]}"#, under: key)

        AgentFolderHistory.record(directory: "/b", agentID: "claude", macName: "M", in: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentFolderHistory.load(from: defaults).map(\.path) == ["/b"])
    }

    @Test func oneKindOfFolderHistoryCleared() {
        let key = AgentFolderHistory.key
        let (defaults, bytes) = defaults(holding: #"[{"agentID":"claude","path":"/a","macName":"M","da"#, under: key)

        AgentFolderHistory.clear(agentID: AgentFolderHistory.terminalAgentID, in: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(AgentFolderHistory.load(from: defaults).isEmpty)
    }

    @Test func aPromptTemplateSaved() {
        let key = "Peering.promptTemplates"
        let (defaults, bytes) = defaults(holding: #"{"version":2,"templates":[{"text":"run the tests"}]}"#, under: key)

        var templates = PromptTemplates.load(from: defaults)
        templates.add("fix and commit")
        templates.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(PromptTemplates.load(from: defaults).entries.map(\.text) == ["fix and commit"])
    }

    @Test func theSourceAMacWasLeftOn() {
        let key = "Peering.chosenSources"
        let (defaults, bytes) = defaults(holding: #"{"other-mac":{"browserTab":{"_0":4}}}"#, under: key)

        ChosenSourceStore.save(.window(17), hostID: "mac", to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(ChosenSourceStore.load(hostID: "mac", from: defaults) == CaptureSource.window(17))
    }

    @Test func anArrangementSavedOrClearedOnConnecting() {
        let key = "Peering.mosaicArrangements"
        let (defaults, bytes) = defaults(holding: #"{"other-mac":[{"source":{"browserTab":{"_0":4}},"weight":1}]}"#, under: key)
        let choices = [MosaicChoice(source: .display(1), weight: 3), MosaicChoice(source: .window(17))]

        MosaicArrangementStore.save([], hostID: "mac", to: defaults)
        #expect(defaults.data(forKey: key + ".unreadable") == bytes)

        MosaicArrangementStore.save(choices, hostID: "mac", to: defaults)
        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(MosaicArrangementStore.load(hostID: "mac", from: defaults) == choices)
    }

    @Test func aFinishedSessionFiledInTheHistory() {
        let key = "Peering.sessionHistory"
        let (defaults, bytes) = defaults(holding: #"[{"id":"A","hostName":"Mac","path":"Mesh"}]"#, under: key)
        let record = ClientSessionRecord(
            id: UUID(), hostID: "mac", hostName: "Mac",
            startedAt: Date(timeIntervalSince1970: 0), endedAt: Date(timeIntervalSince1970: 60),
            path: .lan, videoBytesReceived: 5, logs: []
        )

        #expect(SessionHistoryStore.load(from: defaults).isEmpty)
        #expect(defaults.data(forKey: key) == bytes)

        SessionHistoryStore.save([record], to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(SessionHistoryStore.load(from: defaults) == [record])
    }

    @Test func aSessionRecordFromBeforeItsLaterFieldsStillLoadsFromTheHistory() {
        let id = UUID()
        let old = #"[{"id":"\#(id.uuidString)","hostName":"Mac","startedAt":0,"endedAt":60,"path":"LAN","videoBytesReceived":5,"logs":[]}]"#
        let (defaults, _) = defaults(holding: old, under: "Peering.sessionHistory")

        let loaded = SessionHistoryStore.load(from: defaults)

        #expect(loaded.map(\.id) == [id])
        #expect(loaded.first?.connectedSeconds == 60)
    }
}
