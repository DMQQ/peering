import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Agent guard store")
struct AgentGuardStoreTests {
    private let temporary = TemporaryDefaults()

    private func store() -> AgentGuardStore {
        AgentGuardStore(defaults: temporary.make())
    }

    @Test("a cap is kept per chat and an empty one removes it")
    func caps() throws {
        let store = store()
        let id = UUID()
        try store.setCap(AgentSpendingCap(costUSD: 3), for: id)
        #expect(store.cap(for: id) == AgentSpendingCap(costUSD: 3))
        try store.setCap(AgentSpendingCap(), for: id)
        #expect(store.cap(for: id) == nil)
    }

    @Test("caps of chats the Mac no longer lists are dropped")
    func pruning() throws {
        let store = store()
        let kept = UUID(), gone = UUID()
        try store.setCap(AgentSpendingCap(contextPercent: 50), for: kept)
        try store.setCap(AgentSpendingCap(contextPercent: 60), for: gone)
        try store.keepCaps(only: [kept])
        #expect(store.caps().keys.sorted { $0.uuidString < $1.uuidString } == [kept])
    }

    @Test("given warnings survive a new store over the same defaults")
    func warnings() {
        let defaults = temporary.make()
        AgentGuardStore(defaults: defaults).givenWarnings = ["1-80"]
        #expect(AgentGuardStore(defaults: defaults).givenWarnings == ["1-80"])
    }

    @Test("past forty, the oldest warnings are forgotten and the newest is kept, so it is not given twice")
    func warningLimit() throws {
        let store = store()
        for window in 0..<25 { try warn(at: window, in: store) }

        #expect(store.givenWarnings == Set((5..<25).flatMap { ["\(resetTime($0))-80", "\(resetTime($0))-95"] }))
        var given = store.givenWarnings
        #expect(AgentLimitWarning.due(in: limits(window: 24, used: 0.96), given: &given) == nil)
    }

    @Test("a banner closed in a chat stays closed, apart from the warnings given")
    func dismissed() {
        let defaults = temporary.make()
        AgentGuardStore(defaults: defaults).dismissedWarnings = ["1800000000-80"]
        #expect(AgentGuardStore(defaults: defaults).dismissedWarnings == ["1800000000-80"])
        #expect(AgentGuardStore(defaults: defaults).givenWarnings.isEmpty)
    }

    @Test("past forty, the oldest closed banners are forgotten and the newest stay closed")
    func dismissedLimit() {
        let store = store()
        store.dismissedWarnings = Set((0..<45).map { "\(resetTime($0))-80" })
        #expect(store.dismissedWarnings == Set((5..<45).map { "\(resetTime($0))-80" }))
    }

    /// Both warnings of one five-hour window, saved as the app saves them.
    private func warn(at window: Int, in store: AgentGuardStore) throws {
        var given = store.givenWarnings
        for used in [0.81, 0.96] { try #require(AgentLimitWarning.due(in: limits(window: window, used: used), given: &given) != nil) }
        store.givenWarnings = given
    }

    private func resetTime(_ window: Int) -> Int { 1_800_000_000 + window * 5 * 3600 }

    private func limits(window: Int, used: Double) -> [AgentUsageLimit] {
        [AgentUsageLimit(label: "5 hours", usedFraction: used, resetsAt: Date(timeIntervalSince1970: Double(resetTime(window))))]
    }
}
