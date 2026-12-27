import CoreGraphics
import Foundation
import RemoteCore

enum AgentEventWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case snapshot, created, stream, replay, directory, browseFailure, browseWaiting, changes, gitResult, closed
        case modelChanged, permissionModeChanged, usageChanged, failed, resumable, resumablePeek, queueChanged, github
        case githubResult, routines
    }

    static let all: [AgentEvent] = [
        .snapshot([WireSampleValues.agentSession]),
        .created(WireSampleValues.agentSession),
        .stream(sessionID: WireSampleValues.id, event: WireSampleValues.streamEvent),
        .replay(sessionID: WireSampleValues.id, events: [WireSampleValues.streamEvent], isLast: true, truncatedAtFront: false),
        .directory(path: "/tmp", entries: [WireSampleValues.entry], truncated: false),
        .browseFailure(path: "/root", message: "denied"),
        .browseWaiting(path: "/Volumes/x", message: "waiting"),
        .changes(sessionID: WireSampleValues.id, report: AgentChangesReport(isRepository: true, files: [AgentChangedFile(path: "a.txt", kind: .modified, added: 2, removed: 1, diff: "+a")], paths: ["a.txt"], truncated: false, branch: AgentGitBranch(head: "main", upstream: "origin/main", remote: "origin", mergeRef: "refs/heads/main", ahead: 1, behind: 0))),
        .gitResult(sessionID: WireSampleValues.id, result: AgentGitResult(operation: .push, succeeded: true, message: "pushed")),
        .closed(sessionID: WireSampleValues.id),
        .modelChanged(sessionID: WireSampleValues.id, model: "large"),
        .permissionModeChanged(sessionID: WireSampleValues.id, mode: .plan),
        .usageChanged(sessionID: WireSampleValues.id, usage: AgentUsage(contextUsedTokens: 100, contextWindowTokens: 1000, inputTokens: 10, cachedTokens: 5, outputTokens: 20, costUSD: 0.5, limits: [AgentUsageLimit(label: "week", usedFraction: 0.25, resetsAt: WireSampleValues.date)])),
        .failed(sessionID: WireSampleValues.id, message: "crashed"),
        .resumable([AgentResumableSession(agentID: "claude", cliSessionID: "cli-1", directory: "/tmp/site", title: "Site", modifiedAt: WireSampleValues.date, mayBeOpenElsewhere: false)]),
        .resumablePeek(cliSessionID: "cli-1", events: [WireSampleValues.streamEvent]),
        .queueChanged(sessionID: WireSampleValues.id, prompts: ["then test"]),
        .github(sessionID: WireSampleValues.id, report: AgentGitHubReport(problem: nil, branch: "main", pullRequest: AgentGitHubPullRequest(number: 12, title: "Fix", url: "https://example.com/12", state: "OPEN", isDraft: false, mergeable: "MERGEABLE", reviewDecision: "APPROVED", headCommit: "abc123", checks: AgentGitHubChecks(passed: 3, failed: 0, pending: 1)), runs: [AgentGitHubRun(id: 99, name: "CI", title: "Fix", status: "completed", conclusion: "success", url: "https://example.com/r/99")])),
        .githubResult(sessionID: WireSampleValues.id, result: AgentGitHubResult(action: .rerunFailedJobs(runID: 99), succeeded: true, message: "started")),
        .routines([WireSampleValues.routine]),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentEvent) -> Name {
        switch value {
        case .snapshot: .snapshot
        case .created: .created
        case .stream: .stream
        case .replay: .replay
        case .directory: .directory
        case .browseFailure: .browseFailure
        case .browseWaiting: .browseWaiting
        case .changes: .changes
        case .gitResult: .gitResult
        case .closed: .closed
        case .modelChanged: .modelChanged
        case .permissionModeChanged: .permissionModeChanged
        case .usageChanged: .usageChanged
        case .failed: .failed
        case .resumable: .resumable
        case .resumablePeek: .resumablePeek
        case .queueChanged: .queueChanged
        case .github: .github
        case .githubResult: .githubResult
        case .routines: .routines
        }
    }

    static let golden: [Name: String] = [
        .snapshot: #"{"snapshot":{"_0":[{"agentID":"claude","createdAt":700000000,"directory":"\/tmp\/site","id":"00010203-0405-0607-0809-0A0B0C0D0E0F","lastIndex":7,"model":"large","modelChoices":["large","small"],"permissionMode":"acceptEdits","permissionModes":["manual","acceptEdits"],"state":"working","title":"Site","usage":{"cachedTokens":0,"inputTokens":10,"limits":[],"outputTokens":0}}]}}"#,
        .created: #"{"created":{"_0":{"agentID":"claude","createdAt":700000000,"directory":"\/tmp\/site","id":"00010203-0405-0607-0809-0A0B0C0D0E0F","lastIndex":7,"model":"large","modelChoices":["large","small"],"permissionMode":"acceptEdits","permissionModes":["manual","acceptEdits"],"state":"working","title":"Site","usage":{"cachedTokens":0,"inputTokens":10,"limits":[],"outputTokens":0}}}}"#,
        .stream: #"{"stream":{"event":{"index":7,"payload":{"toolStarted":{"call":{"detail":"2 lines","diff":"+a","filePath":"\/tmp\/a.txt","id":"c1","name":"Write","plan":[{"status":"inProgress","text":"Edit"}],"questions":[{"header":"Pick","options":[{"detail":"do it","label":"Yes"}],"question":"Which?"}],"title":"Write a.txt"}}}},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .replay: #"{"replay":{"events":[{"index":7,"payload":{"toolStarted":{"call":{"detail":"2 lines","diff":"+a","filePath":"\/tmp\/a.txt","id":"c1","name":"Write","plan":[{"status":"inProgress","text":"Edit"}],"questions":[{"header":"Pick","options":[{"detail":"do it","label":"Yes"}],"question":"Which?"}],"title":"Write a.txt"}}}}],"isLast":true,"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","truncatedAtFront":false}}"#,
        .directory: #"{"directory":{"entries":[{"isDirectory":false,"isSymlink":false,"modified":700000000,"name":"a.txt","permissions":"-rw-r--r--","size":2}],"path":"\/tmp","truncated":false}}"#,
        .browseFailure: #"{"browseFailure":{"message":"denied","path":"\/root"}}"#,
        .browseWaiting: #"{"browseWaiting":{"message":"waiting","path":"\/Volumes\/x"}}"#,
        .changes: #"{"changes":{"report":{"branch":{"ahead":1,"behind":0,"head":"main","mergeRef":"refs\/heads\/main","remote":"origin","upstream":"origin\/main"},"files":[{"added":2,"diff":"+a","kind":"modified","path":"a.txt","removed":1}],"isRepository":true,"paths":["a.txt"],"truncated":false},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .gitResult: #"{"gitResult":{"result":{"message":"pushed","operation":"push","succeeded":true},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .closed: #"{"closed":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .modelChanged: #"{"modelChanged":{"model":"large","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .permissionModeChanged: #"{"permissionModeChanged":{"mode":"plan","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .usageChanged: #"{"usageChanged":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","usage":{"cachedTokens":5,"contextUsedTokens":100,"contextWindowTokens":1000,"costUSD":0.5,"inputTokens":10,"limits":[{"label":"week","resetsAt":700000000,"usedFraction":0.25}],"outputTokens":20}}}"#,
        .failed: #"{"failed":{"message":"crashed","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .resumable: #"{"resumable":{"_0":[{"agentID":"claude","cliSessionID":"cli-1","directory":"\/tmp\/site","mayBeOpenElsewhere":false,"modifiedAt":700000000,"title":"Site"}]}}"#,
        .resumablePeek: #"{"resumablePeek":{"cliSessionID":"cli-1","events":[{"index":7,"payload":{"toolStarted":{"call":{"detail":"2 lines","diff":"+a","filePath":"\/tmp\/a.txt","id":"c1","name":"Write","plan":[{"status":"inProgress","text":"Edit"}],"questions":[{"header":"Pick","options":[{"detail":"do it","label":"Yes"}],"question":"Which?"}],"title":"Write a.txt"}}}}]}}"#,
        .queueChanged: #"{"queueChanged":{"prompts":["then test"],"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .github: #"{"github":{"report":{"branch":"main","pullRequest":{"checks":{"failed":0,"passed":3,"pending":1},"headCommit":"abc123","isDraft":false,"mergeable":"MERGEABLE","number":12,"reviewDecision":"APPROVED","state":"OPEN","title":"Fix","url":"https:\/\/example.com\/12"},"runs":[{"conclusion":"success","id":99,"name":"CI","status":"completed","title":"Fix","url":"https:\/\/example.com\/r\/99"}]},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .githubResult: #"{"githubResult":{"result":{"action":{"rerunFailedJobs":{"runID":99}},"message":"started","succeeded":true},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .routines: #"{"routines":{"_0":[{"agentID":"claude","directory":"\/tmp\/site","id":"00010203-0405-0607-0809-0A0B0C0D0E0F","isEnabled":true,"lastRun":{"detail":"ok","outcome":"succeeded","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","startedAt":700000000},"name":"Nightly","nextRunAt":700000000,"notifiesWhenDone":true,"permissionMode":"auto","prompt":"test","schedule":{"daily":{"hour":9,"minute":15,"weekdays":[2]}},"stopAfterMinutes":20}]}}"#,
    ]
}

enum AgentStreamPayloadWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case sessionReady, userPrompt, turnStarted, textDelta, textFinal, thinking, toolStarted, toolFinished
        case approvalRequested, approvalResolved, turnFinished, notice, failure, sessionExited, child
    }

    static let all: [AgentStreamEvent.Payload] = [
        .sessionReady(agentID: "claude", cliSessionID: "cli-1", model: "large", directory: "/tmp/site"),
        .userPrompt(text: "fix it"),
        .turnStarted,
        .textDelta(text: "Loo"),
        .textFinal(text: "Looking."),
        .thinking(text: "hm"),
        .toolStarted(call: WireSampleValues.toolCall),
        .toolFinished(callID: "c1", ok: true, output: "done", truncated: false),
        .approvalRequested(approvalID: "a1", call: WireSampleValues.toolCall, reason: "writes a file"),
        .approvalResolved(approvalID: "a1", decision: .choose(["Yes"])),
        .turnFinished(summary: AgentTurnSummary(ok: true, stopped: false, costUSD: 0.5, inputTokens: 10, outputTokens: 20, duration: 3.5, model: "large")),
        .notice(text: "compacted"),
        .failure(message: "crashed"),
        .sessionExited(status: 0),
        .child(parentCallID: "c1", event: .textFinal(text: "sub")),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentStreamEvent.Payload) -> Name {
        switch value {
        case .sessionReady: .sessionReady
        case .userPrompt: .userPrompt
        case .turnStarted: .turnStarted
        case .textDelta: .textDelta
        case .textFinal: .textFinal
        case .thinking: .thinking
        case .toolStarted: .toolStarted
        case .toolFinished: .toolFinished
        case .approvalRequested: .approvalRequested
        case .approvalResolved: .approvalResolved
        case .turnFinished: .turnFinished
        case .notice: .notice
        case .failure: .failure
        case .sessionExited: .sessionExited
        case .child: .child
        }
    }

    static let golden: [Name: String] = [
        .sessionReady: #"{"sessionReady":{"agentID":"claude","cliSessionID":"cli-1","directory":"\/tmp\/site","model":"large"}}"#,
        .userPrompt: #"{"userPrompt":{"text":"fix it"}}"#,
        .turnStarted: #"{"turnStarted":{}}"#,
        .textDelta: #"{"textDelta":{"text":"Loo"}}"#,
        .textFinal: #"{"textFinal":{"text":"Looking."}}"#,
        .thinking: #"{"thinking":{"text":"hm"}}"#,
        .toolStarted: #"{"toolStarted":{"call":{"detail":"2 lines","diff":"+a","filePath":"\/tmp\/a.txt","id":"c1","name":"Write","plan":[{"status":"inProgress","text":"Edit"}],"questions":[{"header":"Pick","options":[{"detail":"do it","label":"Yes"}],"question":"Which?"}],"title":"Write a.txt"}}}"#,
        .toolFinished: #"{"toolFinished":{"callID":"c1","ok":true,"output":"done","truncated":false}}"#,
        .approvalRequested: #"{"approvalRequested":{"approvalID":"a1","call":{"detail":"2 lines","diff":"+a","filePath":"\/tmp\/a.txt","id":"c1","name":"Write","plan":[{"status":"inProgress","text":"Edit"}],"questions":[{"header":"Pick","options":[{"detail":"do it","label":"Yes"}],"question":"Which?"}],"title":"Write a.txt"},"reason":"writes a file"}}"#,
        .approvalResolved: #"{"approvalResolved":{"approvalID":"a1","decision":{"choose":{"_0":["Yes"]}}}}"#,
        .turnFinished: #"{"turnFinished":{"summary":{"costUSD":0.5,"duration":3.5,"inputTokens":10,"model":"large","ok":true,"outputTokens":20,"stopped":false}}}"#,
        .notice: #"{"notice":{"text":"compacted"}}"#,
        .failure: #"{"failure":{"message":"crashed"}}"#,
        .sessionExited: #"{"sessionExited":{"status":0}}"#,
        .child: #"{"child":{"event":{"textFinal":{"text":"sub"}},"parentCallID":"c1"}}"#,
    ]
}
