import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct LiveActivityChatRecapTests {
    private let t0 = ContinuousClock.now

    private func observed(_ id: String, _ state: AgentSessionState, recap: String? = nil) -> LiveActivityChatTracker.Observed {
        .init(id: id, state: state, recap: recap)
    }

    @Test func aFinishedChatCarriesTheRecapOfItsLastTurn() {
        var tracker = LiveActivityChatTracker()
        _ = tracker.observe([observed("a", .working)], symbol: "s", now: t0)
        _ = tracker.observe([observed("a", .idle, recap: "Changed 2 files")], symbol: "s", now: t0.advanced(by: .seconds(1)))
        let chats = tracker.observe([observed("a", .idle, recap: "Changed 2 files")], symbol: "s", now: t0.advanced(by: .seconds(12)))
        #expect(chats.map(\.state) == [.finished])
        #expect(chats.first?.recap == "Changed 2 files")
    }

    @Test func aFailedChatNeverShowsARecap() {
        var tracker = LiveActivityChatTracker()
        _ = tracker.observe([observed("a", .working, recap: "old")], symbol: "s", now: t0)
        let chats = tracker.observe([observed("a", .failed, recap: "old")], symbol: "s", now: t0.advanced(by: .seconds(1)))
        #expect(chats.map(\.state) == [.failed])
        #expect(chats.first?.recap == nil)
    }

    @Test func aFinishedChatWithNoRecapShowsNone() {
        var tracker = LiveActivityChatTracker()
        _ = tracker.observe([observed("a", .working)], symbol: "s", now: t0)
        _ = tracker.observe([observed("a", .idle)], symbol: "s", now: t0.advanced(by: .seconds(1)))
        let chats = tracker.observe([observed("a", .idle)], symbol: "s", now: t0.advanced(by: .seconds(12)))
        #expect(chats.first?.recap == nil)
    }

    @Test func twoListingsOfOneChatKeepTheFirstRecap() {
        var tracker = LiveActivityChatTracker()
        _ = tracker.observe([observed("a", .working)], symbol: "s", now: t0)
        _ = tracker.observe([observed("a", .idle, recap: "first"), observed("a", .idle, recap: "second")], symbol: "s", now: t0.advanced(by: .seconds(1)))
        let chats = tracker.observe([observed("a", .idle, recap: "first"), observed("a", .idle, recap: "second")], symbol: "s", now: t0.advanced(by: .seconds(12)))
        #expect(chats.first?.recap == "first")
    }
}
