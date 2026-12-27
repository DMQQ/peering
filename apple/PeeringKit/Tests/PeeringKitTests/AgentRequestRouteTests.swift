import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct AgentRequestRouteTests {
    private typealias Name = AgentRequestSamples.Name

    private let chat = AgentRequestSamples.chat
    private let routine = AgentRequestSamples.routine

    private func names(where holds: (AgentRequestRoute) -> Bool) -> Set<Name> {
        AgentRequestSamples.names { holds(AgentRequestRoute($0)) }
    }

    private var chats: Set<Name> { names { if case .chats = $0 { true } else { false } } }
    private var away: Set<Name> { names { if case .away = $0 { true } else { false } } }
    private var routines: Set<Name> { names { if case .routines = $0 { true } else { false } } }

    @Test func theSamplesHoldOneOfEveryRequest() {
        let sampled = AgentRequestSamples.all.map(AgentRequestSamples.name(of:))
        #expect(Set(sampled) == Set(Name.allCases))
        #expect(sampled.count == Name.allCases.count)
    }

    // MARK: - Which part answers

    @Test func theSessionManagerAnswersWhatConcernsAChatAndItsFolder() {
        #expect(chats == [
            .list, .history, .start, .prompt, .approval, .interrupt, .setModel, .setPermissionMode, .close, .browse,
            .changes, .commit, .push, .github, .githubAction,
            .listResumable, .resume, .peekResumable, .pause, .queue, .unqueue,
        ])
    }

    @Test func workingWhileAwayIsFourRequests() {
        #expect(away == [.setAlertPreference, .setSpendingCap, .releaseHeld, .approvePlan])
    }

    @Test func theSchedulerAnswersOnlyTheRoutineRequests() {
        #expect(routines == [.listRoutines, .saveRoutine, .deleteRoutine, .runRoutineNow])
    }

    /// A request two parts answered would be carried out twice, and one that none did is dropped.
    @Test func everyRequestHasExactlyOneOwner() {
        #expect(chats.union(away).union(routines) == Set(Name.allCases))
        #expect(chats.count + away.count + routines.count == Name.allCases.count)
    }

    // MARK: - Payloads

    @Test func aChatRequestIsHandedOnAsThePhoneSentIt() {
        let sent: [(AgentRequest, AgentRequestRoute.ChatRequest)] = [
            (.list, .list),
            (.history(sessionID: chat, since: 12), .history(sessionID: chat, since: 12)),
            (.start(agentID: "codex", directory: nil), .start(agentID: "codex", directory: nil)),
            (.prompt(sessionID: chat, text: "Go on."), .prompt(sessionID: chat, text: "Go on.")),
            (
                .approval(sessionID: chat, approvalID: "ask-1", decision: .choose(["b"])),
                .approval(sessionID: chat, approvalID: "ask-1", decision: .choose(["b"]))
            ),
            (.interrupt(sessionID: chat), .interrupt(sessionID: chat)),
            (.setModel(sessionID: chat, model: nil), .setModel(sessionID: chat, model: nil)),
            (.setPermissionMode(sessionID: chat, mode: .plan), .setPermissionMode(sessionID: chat, mode: .plan)),
            (.close(sessionID: chat), .close(sessionID: chat)),
            (.browse(path: "/tmp"), .browse(path: "/tmp")),
            (.changes(sessionID: chat), .changes(sessionID: chat)),
            (
                .commit(sessionID: chat, paths: ["a", "b"], message: "Fix the build"),
                .commit(sessionID: chat, paths: ["a", "b"], message: "Fix the build")
            ),
            (.push(sessionID: chat), .push(sessionID: chat)),
            (.github(sessionID: chat), .github(sessionID: chat)),
            (
                .githubAction(sessionID: chat, action: .rerunFailedJobs(runID: 77)),
                .githubAction(sessionID: chat, action: .rerunFailedJobs(runID: 77))
            ),
            (.listResumable, .listResumable),
            (.resume(agentID: "claude", cliSessionID: "cli-1"), .resume(agentID: "claude", cliSessionID: "cli-1")),
            (.peekResumable(cliSessionID: "cli-1"), .peekResumable(cliSessionID: "cli-1")),
            (.pause(sessionID: chat), .pause(sessionID: chat)),
            (.queue(sessionID: chat, text: "Then the docs."), .queue(sessionID: chat, text: "Then the docs.")),
            (
                .unqueue(sessionID: chat, index: 2, text: "Then the docs."),
                .unqueue(sessionID: chat, index: 2, text: "Then the docs.")
            ),
        ]
        #expect(Set(sent.map { AgentRequestSamples.name(of: $0.0) }) == chats)
        for (request, own) in sent {
            #expect(AgentRequestRoute(request) == .chats(own), "\(AgentRequestSamples.name(of: request))")
        }
    }

    @Test func anAwayRequestIsHandedOnAsThePhoneSentIt() {
        let cap = AgentSpendingCap(costUSD: 5, contextPercent: 80)
        let sent: [(AgentRequest, AgentRequestRoute.AwayRequest)] = [
            (.setAlertPreference(decisionsOnly: true), .setAlertPreference(decisionsOnly: true)),
            (.setSpendingCap(sessionID: chat, cap: cap), .setSpendingCap(sessionID: chat, cap: cap)),
            (.setSpendingCap(sessionID: chat, cap: nil), .setSpendingCap(sessionID: chat, cap: nil)),
            (.releaseHeld(sessionID: chat), .releaseHeld(sessionID: chat)),
            (
                .approvePlan(sessionID: chat, approvalID: "plan-1", acceptEditsForTurn: true),
                .approvePlan(sessionID: chat, approvalID: "plan-1", acceptEditsForTurn: true)
            ),
        ]
        #expect(Set(sent.map { AgentRequestSamples.name(of: $0.0) }) == away)
        for (request, own) in sent {
            #expect(AgentRequestRoute(request) == .away(own), "\(AgentRequestSamples.name(of: request))")
        }
    }

    @Test func aRoutineRequestIsHandedOnAsThePhoneSentIt() {
        let sent: [(AgentRequest, AgentRequestRoute.RoutineRequest)] = [
            (.listRoutines, .list),
            (.saveRoutine(routine), .save(routine)),
            (.deleteRoutine(id: routine.id), .delete(id: routine.id)),
            (.runRoutineNow(id: routine.id), .runNow(id: routine.id)),
        ]
        #expect(Set(sent.map { AgentRequestSamples.name(of: $0.0) }) == routines)
        for (request, own) in sent {
            #expect(AgentRequestRoute(request) == .routines(own), "\(AgentRequestSamples.name(of: request))")
        }
    }
}
