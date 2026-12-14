import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct LiveActivityPushPlannerEdgeTests {
    private let t0 = ContinuousClock.now

    private func tokens(_ kind: LiveActivityKind, token: String?, start: String?) -> ActivityTokenPayload {
        ActivityTokenPayload(activity: kind, pushToken: token, pushToStartToken: start, environment: .production)
    }

    private func truth(_ phase: LiveActivityTruth.Phase = .active, chats: [LiveActivityChat] = []) -> LiveActivityTruth {
        LiveActivityTruth(phase: phase, startedAt: Date(timeIntervalSince1970: 999_000), path: .lan, chats: chats)
    }

    private func chat(_ state: LiveActivityChat.State) -> LiveActivityChat {
        LiveActivityChat(id: "c", symbol: "sparkles", state: state)
    }

    private func chatPlanner(token: String? = "aa", start: String? = "bb") -> LiveActivityPushPlanner {
        var planner = LiveActivityPushPlanner()
        planner.tokensChanged(tokens(.agentChat, token: token, start: start))
        return planner
    }

    @Test func forgettingTheCardTokenLeavesTheStartTokenToBringTheCardBack() {
        var planner = chatPlanner()
        planner.forget(token: "aa")
        let commands = planner.observe(truth(chats: [chat(.needsYou)]), presence: .background, now: t0)
        #expect(commands.map(\.event) == [.start])
        #expect(commands.first?.token == "bb")
    }

    @Test func forgettingTheOnlyTokenDropsTheChannel() {
        var planner = chatPlanner(token: "aa", start: nil)
        planner.forget(token: "aa")
        #expect(planner.observe(truth(chats: [chat(.needsYou)]), presence: .background, now: t0).isEmpty)
        #expect(planner.nextDue == nil)
    }

    @Test func forgettingAnUnrelatedTokenChangesNothing() {
        var planner = chatPlanner(token: "aa", start: nil)
        planner.forget(token: "zz")
        #expect(planner.observe(truth(chats: [chat(.working)]), presence: .background, now: t0).map(\.token) == ["aa"])
    }

    @Test func forgettingTheStartTokenKeepsTheCardAndSendsItsStateAgain() {
        var planner = chatPlanner()
        let working = truth(chats: [chat(.working)])
        #expect(planner.observe(working, presence: .background, now: t0).count == 1)
        #expect(planner.observe(working, presence: .background, now: t0.advanced(by: .seconds(2))).isEmpty)
        planner.forget(token: "bb")
        let again = planner.observe(working, presence: .background, now: t0.advanced(by: .seconds(4)))
        #expect(again.map(\.token) == ["aa"])
    }

    @Test func nothingIsPlannedBeforeTheMacHasAnyTruth() {
        var planner = chatPlanner()
        #expect(planner.observe(nil, presence: .background, now: t0).isEmpty)
    }

    @Test func aStartAskedForInsideTheGapIsHeldAndGoesOutWhenDue() {
        var planner = chatPlanner(token: nil, start: "bb")
        #expect(planner.observe(truth(chats: [chat(.needsYou)]), presence: .background, now: t0).map(\.event) == [.start])
        #expect(planner.observe(truth(chats: [chat(.working)]), presence: .background, now: t0.advanced(by: .milliseconds(100))).isEmpty)
        #expect(planner.observe(truth(chats: [chat(.needsYou)]), presence: .background, now: t0.advanced(by: .milliseconds(500))).isEmpty)
        #expect(planner.nextDue != nil)
        #expect(planner.due(now: t0.advanced(by: .milliseconds(1_600))).map(\.event) == [.start])
    }

    @Test func aFinishedCardIsDueForTakingDownWhenItsLingerRunsOut() {
        var planner = chatPlanner(token: "aa", start: nil)
        _ = planner.observe(truth(chats: [chat(.finished)]), presence: .background, now: t0)
        _ = planner.due(now: t0.advanced(by: .seconds(5)))
        #expect(planner.nextDue == t0.advanced(by: .seconds(LiveActivityPushPlanner.finishedLinger)))
    }

    @Test func aChatCardEndsWhenTheMacStopsHosting() {
        var planner = chatPlanner(token: "aa", start: nil)
        _ = planner.observe(truth(chats: [chat(.working)]), presence: .background, now: t0)
        let commands = planner.observe(truth(.ended, chats: [chat(.working)]), presence: .background, now: t0.advanced(by: .seconds(5)))
        #expect(commands.map(\.event) == [.end])
    }

    @Test func aFinishedChatCardEndsWithNoLingerOnTheLockScreen() {
        var planner = chatPlanner(token: "aa", start: nil)
        _ = planner.observe(truth(chats: [chat(.finished)]), presence: .background, now: t0)
        let commands = planner.observe(truth(.ended, chats: [chat(.finished)]), presence: .background, now: t0.advanced(by: .seconds(5)))
        #expect(commands.first?.dismissalSeconds == 0)
    }
}
