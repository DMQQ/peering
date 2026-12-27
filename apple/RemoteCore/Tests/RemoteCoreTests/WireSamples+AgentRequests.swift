import CoreGraphics
import Foundation
import RemoteCore

enum AgentRequestWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case list, history, start, prompt, approval, interrupt, setModel, setPermissionMode, close, browse, changes, commit
        case push, listResumable, resume, peekResumable, pause, queue, unqueue, setAlertPreference, setSpendingCap
        case releaseHeld, approvePlan, github, githubAction, listRoutines, saveRoutine, deleteRoutine, runRoutineNow
    }

    static let all: [AgentRequest] = [
        .list,
        .history(sessionID: WireSampleValues.id, since: 12),
        .start(agentID: "claude", directory: "/tmp/site"),
        .prompt(sessionID: WireSampleValues.id, text: "fix it"),
        .approval(sessionID: WireSampleValues.id, approvalID: "a1", decision: .allow),
        .interrupt(sessionID: WireSampleValues.id),
        .setModel(sessionID: WireSampleValues.id, model: "large"),
        .setPermissionMode(sessionID: WireSampleValues.id, mode: .acceptEdits),
        .close(sessionID: WireSampleValues.id),
        .browse(path: "/tmp"),
        .changes(sessionID: WireSampleValues.id),
        .commit(sessionID: WireSampleValues.id, paths: ["a.txt"], message: "Fix it"),
        .push(sessionID: WireSampleValues.id),
        .listResumable,
        .resume(agentID: "claude", cliSessionID: "cli-1"),
        .peekResumable(cliSessionID: "cli-1"),
        .pause(sessionID: WireSampleValues.id),
        .queue(sessionID: WireSampleValues.id, text: "then test"),
        .unqueue(sessionID: WireSampleValues.id, index: 0, text: "then test"),
        .setAlertPreference(decisionsOnly: true),
        .setSpendingCap(sessionID: WireSampleValues.id, cap: AgentSpendingCap(costUSD: 2.5, contextPercent: 80)),
        .releaseHeld(sessionID: WireSampleValues.id),
        .approvePlan(sessionID: WireSampleValues.id, approvalID: "a1", acceptEditsForTurn: true),
        .github(sessionID: WireSampleValues.id),
        .githubAction(sessionID: WireSampleValues.id, action: .createPullRequest(draft: true)),
        .listRoutines,
        .saveRoutine(WireSampleValues.routine),
        .deleteRoutine(id: WireSampleValues.id),
        .runRoutineNow(id: WireSampleValues.id),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentRequest) -> Name {
        switch value {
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

    static let golden: [Name: String] = [
        .list: #"{"list":{}}"#,
        .history: #"{"history":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","since":12}}"#,
        .start: #"{"start":{"agentID":"claude","directory":"\/tmp\/site"}}"#,
        .prompt: #"{"prompt":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","text":"fix it"}}"#,
        .approval: #"{"approval":{"approvalID":"a1","decision":{"allow":{}},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .interrupt: #"{"interrupt":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .setModel: #"{"setModel":{"model":"large","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .setPermissionMode: #"{"setPermissionMode":{"mode":"acceptEdits","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .close: #"{"close":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .browse: #"{"browse":{"path":"\/tmp"}}"#,
        .changes: #"{"changes":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .commit: #"{"commit":{"message":"Fix it","paths":["a.txt"],"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .push: #"{"push":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .listResumable: #"{"listResumable":{}}"#,
        .resume: #"{"resume":{"agentID":"claude","cliSessionID":"cli-1"}}"#,
        .peekResumable: #"{"peekResumable":{"cliSessionID":"cli-1"}}"#,
        .pause: #"{"pause":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .queue: #"{"queue":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","text":"then test"}}"#,
        .unqueue: #"{"unqueue":{"index":0,"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","text":"then test"}}"#,
        .setAlertPreference: #"{"setAlertPreference":{"decisionsOnly":true}}"#,
        .setSpendingCap: #"{"setSpendingCap":{"cap":{"contextPercent":80,"costUSD":2.5},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .releaseHeld: #"{"releaseHeld":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .approvePlan: #"{"approvePlan":{"acceptEditsForTurn":true,"approvalID":"a1","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .github: #"{"github":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .githubAction: #"{"githubAction":{"action":{"createPullRequest":{"draft":true}},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .listRoutines: #"{"listRoutines":{}}"#,
        .saveRoutine: #"{"saveRoutine":{"_0":{"agentID":"claude","directory":"\/tmp\/site","id":"00010203-0405-0607-0809-0A0B0C0D0E0F","isEnabled":true,"lastRun":{"detail":"ok","outcome":"succeeded","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","startedAt":700000000},"name":"Nightly","nextRunAt":700000000,"notifiesWhenDone":true,"permissionMode":"auto","prompt":"test","schedule":{"daily":{"hour":9,"minute":15,"weekdays":[2]}},"stopAfterMinutes":20}}}"#,
        .deleteRoutine: #"{"deleteRoutine":{"id":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .runRoutineNow: #"{"runRoutineNow":{"id":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
    ]
}

enum AgentApprovalDecisionWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case allow, deny, choose
    }

    static let all: [AgentApprovalDecision] = [
        .allow,
        .deny,
        .choose(["Yes"]),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentApprovalDecision) -> Name {
        switch value {
        case .allow: .allow
        case .deny: .deny
        case .choose: .choose
        }
    }

    static let golden: [Name: String] = [
        .allow: #"{"allow":{}}"#,
        .deny: #"{"deny":{}}"#,
        .choose: #"{"choose":{"_0":["Yes"]}}"#,
    ]
}

enum AgentGitHubActionWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case createPullRequest, merge, rerunFailedJobs
    }

    static let all: [AgentGitHubAction] = [
        .createPullRequest(draft: true),
        .merge(number: 12, headCommit: "abc123", method: .squash),
        .rerunFailedJobs(runID: 99),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentGitHubAction) -> Name {
        switch value {
        case .createPullRequest: .createPullRequest
        case .merge: .merge
        case .rerunFailedJobs: .rerunFailedJobs
        }
    }

    static let golden: [Name: String] = [
        .createPullRequest: #"{"createPullRequest":{"draft":true}}"#,
        .merge: #"{"merge":{"headCommit":"abc123","method":"squash","number":12}}"#,
        .rerunFailedJobs: #"{"rerunFailedJobs":{"runID":99}}"#,
    ]
}

enum AgentRoutineScheduleWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case every, daily
    }

    static let all: [AgentRoutineSchedule] = [
        .every(minutes: 30),
        .daily(hour: 9, minute: 15, weekdays: [2, 3]),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentRoutineSchedule) -> Name {
        switch value {
        case .every: .every
        case .daily: .daily
        }
    }

    static let golden: [Name: String] = [
        .every: #"{"every":{"minutes":30}}"#,
        .daily: #"{"daily":{"hour":9,"minute":15,"weekdays":[2,3]}}"#,
    ]
}
