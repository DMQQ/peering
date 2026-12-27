import Foundation
import RemoteCore

/// One of every agent request, so a rule about every request is checked against all of them.
enum AgentRequestSamples {
    enum Name: CaseIterable, Sendable {
        case list, history, start, prompt, approval, interrupt, setModel, setPermissionMode, close, browse
        case changes, commit, push, listResumable, resume, peekResumable, pause, queue, unqueue
        case setAlertPreference, setSpendingCap, releaseHeld, approvePlan, github, githubAction
        case listRoutines, saveRoutine, deleteRoutine, runRoutineNow
    }

    static let chat = UUID()
    static let routine = AgentRoutine(
        name: "Morning check",
        agentID: "claude",
        directory: "/tmp/project",
        prompt: "Run the tests.",
        schedule: .every(minutes: 60),
        permissionMode: .manual
    )

    static let all: [AgentRequest] = [
        .list,
        .history(sessionID: chat, since: 12),
        .start(agentID: "claude", directory: "/tmp/project"),
        .prompt(sessionID: chat, text: "Go on."),
        .approval(sessionID: chat, approvalID: "ask-1", decision: .allow),
        .interrupt(sessionID: chat),
        .setModel(sessionID: chat, model: "opus"),
        .setPermissionMode(sessionID: chat, mode: .acceptEdits),
        .close(sessionID: chat),
        .browse(path: "/tmp"),
        .changes(sessionID: chat),
        .commit(sessionID: chat, paths: ["App.swift"], message: "Fix the build"),
        .push(sessionID: chat),
        .listResumable,
        .resume(agentID: "claude", cliSessionID: "cli-1"),
        .peekResumable(cliSessionID: "cli-1"),
        .pause(sessionID: chat),
        .queue(sessionID: chat, text: "Then the docs."),
        .unqueue(sessionID: chat, index: 1, text: "Then the docs."),
        .setAlertPreference(decisionsOnly: true),
        .setSpendingCap(sessionID: chat, cap: AgentSpendingCap(costUSD: 5)),
        .releaseHeld(sessionID: chat),
        .approvePlan(sessionID: chat, approvalID: "plan-1", acceptEditsForTurn: true),
        .github(sessionID: chat),
        .githubAction(sessionID: chat, action: .createPullRequest(draft: true)),
        .listRoutines,
        .saveRoutine(routine),
        .deleteRoutine(id: routine.id),
        .runRoutineNow(id: routine.id),
    ]

    /// No `default`: a request added to the wire does not compile here until it has a name, and then ``all`` fails its test until it has a sample.
    static func name(of request: AgentRequest) -> Name {
        switch request {
        case .list: .list
        case .history: .history
        case .start: .start
        case .prompt: .prompt
        case .approval: .approval
        case .interrupt: .interrupt
        case .setModel: .setModel
        case .setPermissionMode: .setPermissionMode
        case .close: .close
        case .browse: .browse
        case .changes: .changes
        case .commit: .commit
        case .push: .push
        case .listResumable: .listResumable
        case .resume: .resume
        case .peekResumable: .peekResumable
        case .pause: .pause
        case .queue: .queue
        case .unqueue: .unqueue
        case .setAlertPreference: .setAlertPreference
        case .setSpendingCap: .setSpendingCap
        case .releaseHeld: .releaseHeld
        case .approvePlan: .approvePlan
        case .github: .github
        case .githubAction: .githubAction
        case .listRoutines: .listRoutines
        case .saveRoutine: .saveRoutine
        case .deleteRoutine: .deleteRoutine
        case .runRoutineNow: .runRoutineNow
        }
    }

    static func names(where holds: (AgentRequest) -> Bool) -> Set<Name> {
        Set(all.filter(holds).map(name(of:)))
    }
}
