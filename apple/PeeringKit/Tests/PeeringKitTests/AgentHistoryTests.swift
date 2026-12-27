import Foundation
import Testing

@testable import PeeringKit

@Suite("The terminal agents started from this phone")
struct AgentHistoryTests {
    private let temporary = TemporaryDefaults()
    private let start = Date(timeIntervalSinceReferenceDate: 700_000_000)

    @Test func launchesAreKeptNewestFirstWithTheMacTheyRanOn() {
        let defaults = temporary.make()
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start, in: defaults)
        AgentHistory.record(agentID: "codex", macName: "Laptop", at: start + 60, in: defaults)

        let history = AgentHistory.load(from: defaults)

        #expect(history.map(\.agentID) == ["codex", "claude"])
        #expect(history.map(\.macName) == ["Laptop", "Studio"])
        #expect(history.map(\.date) == [start + 60, start])
        #expect(AgentHistory.lastUsed(agentID: "claude", in: history) == start)
        #expect(AgentHistory.lastUsed(agentID: "gemini", in: history) == nil)
    }

    @Test func theOldestLaunchGivesWayAtTheLimit() {
        let defaults = temporary.make()
        for minute in 0...AgentHistory.limit {
            AgentHistory.record(agentID: "agent-\(minute)", macName: "Studio", at: start + Double(minute) * 60, in: defaults)
        }

        let history = AgentHistory.load(from: defaults)

        #expect(history.count == AgentHistory.limit)
        #expect(history.first?.agentID == "agent-\(AgentHistory.limit)")
        #expect(history.last?.agentID == "agent-1")
    }

    @Test func aRestartMovesTheSameEntryToTheTopInsteadOfAddingARow() throws {
        let defaults = temporary.make()
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start, in: defaults)
        AgentHistory.record(agentID: "codex", macName: "Studio", at: start + 60, in: defaults)
        let first = try #require(AgentHistory.load(from: defaults).last)

        AgentHistory.restart(first, macName: "Laptop", at: start + 120, in: defaults)

        let history = AgentHistory.load(from: defaults)
        #expect(history.map(\.agentID) == ["claude", "codex"])
        #expect(history.first == AgentLaunch(id: first.id, agentID: "claude", date: start + 120, macName: "Laptop"))
    }

    @Test func aShellIsAttachedToTheNewestLaunchOfItsAgent() {
        let defaults = temporary.make()
        let shell = UUID()
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start, in: defaults)
        AgentHistory.record(agentID: "codex", macName: "Studio", at: start + 60, in: defaults)
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start + 120, in: defaults)

        AgentHistory.attach(terminalID: shell, toNewest: "claude", in: defaults)

        #expect(AgentHistory.load(from: defaults).map(\.terminalID) == [shell, nil, nil])
    }

    @Test func aShellOfAnAgentNeverLaunchedWritesNothing() {
        let defaults = temporary.make()

        AgentHistory.attach(terminalID: UUID(), toNewest: "claude", in: defaults)

        #expect(defaults.object(forKey: AgentHistory.key) == nil)
    }

    @Test func clearingLeavesAnEmptyHistory() {
        let defaults = temporary.make()
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start, in: defaults)

        AgentHistory.clear(in: defaults)

        #expect(AgentHistory.load(from: defaults).isEmpty)
    }

    @Test func aHistoryWrittenByAnExistingBuildLoads() throws {
        let defaults = temporary.make()
        let older = try #require(UUID(uuidString: "11111111-2222-3333-4444-555555555555"))
        let newer = try #require(UUID(uuidString: "66666666-7777-8888-9999-AAAAAAAAAAAA"))
        let shell = try #require(UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF"))
        let json = """
        [{"id":"\(older)","agentID":"claude","date":700000000,"macName":"Studio"},
         {"id":"\(newer)","agentID":"codex","date":700000060,"macName":"Laptop","terminalID":"\(shell)"}]
        """
        defaults.set(Data(json.utf8), forKey: "Peering.agentHistory")

        #expect(AgentHistory.load(from: defaults) == [
            AgentLaunch(id: newer, agentID: "codex", date: start + 60, macName: "Laptop", terminalID: shell),
            AgentLaunch(id: older, agentID: "claude", date: start, macName: "Studio"),
        ])
    }

    @Test func whatIsWrittenIsThePlainListAnExistingBuildReads() throws {
        let defaults = temporary.make()
        AgentHistory.record(agentID: "claude", macName: "Studio", at: start, in: defaults)

        let stored = try #require(defaults.data(forKey: "Peering.agentHistory"))
        let rows = try #require(try JSONSerialization.jsonObject(with: stored) as? [[String: Any]])

        #expect(rows.count == 1)
        #expect(rows.first?["agentID"] as? String == "claude")
        #expect(rows.first?["macName"] as? String == "Studio")
        #expect(rows.first?["date"] as? Double == 700_000_000)
        #expect((rows.first?["id"] as? String).flatMap(UUID.init(uuidString:)) != nil)
        #expect(rows.first?.keys.sorted() == ["agentID", "date", "id", "macName"])
    }
}
