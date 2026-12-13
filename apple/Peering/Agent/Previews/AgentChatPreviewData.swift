#if DEBUG
import Foundation
import PeeringKit
import RemoteCore
import SwiftUI

/// Chat data for previews, built from the same stream payloads the Mac sends, so every preview draws a transcript the app could really show.
enum AgentChatPreviewData {
    static let diff = """
    @@ -1 +1,6 @@
    -export const sumOf = (items: { price: number; qty: number }[]) => items.reduce((s, i) => s + i.price * i.qty, 0);
    +const DISCOUNT_THRESHOLD = 100;
    +const DISCOUNT_RATE = 0.1;
    +
    +export const sumOf = (items: { price: number; qty: number }[]) => {
    +  const gross = items.reduce((s, i) => s + i.price * i.qty, 0);
    +  return gross > DISCOUNT_THRESHOLD ? gross * (1 - DISCOUNT_RATE) : gross;
    +};
    """

    static let readCall = AgentToolCall(id: "t-read", name: "Read", title: "Read pricing.ts", detail: "src/models/pricing.ts")
    static let editCall = AgentToolCall(id: "t-edit", name: "Edit", title: "Edited pricing.ts", detail: "src/models/pricing.ts", diff: diff)
    static let testCall = AgentToolCall(id: "t-bash", name: "Bash", title: "Run npm test", detail: "npm test --workspace orders")
    static let taskCall = AgentToolCall(id: "t-task", name: "Task", title: "Check every total", detail: "Find each place a total is shown")
    static let planCall = AgentToolCall(
        id: "t-plan", name: "TodoWrite", title: "Updated the plan",
        plan: [
            AgentPlanStep(text: "Read the pricing code", status: .completed),
            AgentPlanStep(text: "Add a 10% discount over $100", status: .inProgress),
            AgentPlanStep(text: "Cover it with tests", status: .pending),
        ]
    )

    static let bashAskReason = "Runs the project's test suite, which writes to the build folder."

    static let questionCall = AgentToolCall(
        id: "q1", name: "AskUserQuestion", title: "Asks a question",
        questions: [
            AgentQuestion(header: "Database", question: "Which database should orders use?", options: [
                AgentToolOption(label: "Postgres", detail: "Already running in staging"),
                AgentToolOption(label: "SQLite", detail: "Simplest for a single writer"),
            ]),
            AgentQuestion(header: "Auth", question: "How should callers authenticate?", options: [
                AgentToolOption(label: "API key"), AgentToolOption(label: "OAuth"),
            ]),
            AgentQuestion(header: "Deploy", question: "Where should it deploy?", options: [
                AgentToolOption(label: "Fly.io"), AgentToolOption(label: "Render"),
            ]),
        ]
    )

    static let planApprovalCall = AgentToolCall(
        id: "p1", name: "ExitPlanMode", title: "Ready to make the change",
        detail: "1. Add the discount to sumOf\n2. Cover the boundary in orders.test.ts\n3. Run the suite"
    )

    // MARK: Payload sequences, one per kind of entry

    static let userText: [AgentStreamEvent.Payload] = [
        .userPrompt(text: "Give orders over $100 a 10% discount and add a test for it."),
    ]

    static let userWithFile: [AgentStreamEvent.Payload] = [
        .userPrompt(text: "Check @src/models/pricing.ts before you change the threshold."),
    ]

    static let replyMarkdown: [AgentStreamEvent.Payload] = [
        .textFinal(text: """
        The discount is in place:

        - orders over $100 get **10% off**
        - `sumOf` is the only place totals are computed, so every route picks it up

        Two tests cover the boundary.
        """),
    ]

    static let replyStreaming: [AgentStreamEvent.Payload] = [
        .turnStarted,
        .textDelta(text: "The discount is in, and I am covering the boundary now"),
    ]

    static let thinkingText = "The totals are computed in one place, so the discount belongs in sumOf rather than in each route that calls it."

    static let thinking: [AgentStreamEvent.Payload] = [.thinking(text: thinkingText)]

    static let toolRunning: [AgentStreamEvent.Payload] = [.toolStarted(call: testCall)]

    static let toolEdit: [AgentStreamEvent.Payload] = [
        .toolStarted(call: editCall),
        .toolFinished(callID: "t-edit", ok: true, output: nil, truncated: false),
    ]

    static let toolDoneWithOutput: [AgentStreamEvent.Payload] = [
        .toolStarted(call: testCall),
        .toolFinished(callID: "t-bash", ok: true, output: "PASS tests/orders.test.ts\n  ok discounts an order just over $100\n  ok leaves an order at $100 alone\n\nTests: 2 passed, 2 total", truncated: false),
    ]

    static let toolFailed: [AgentStreamEvent.Payload] = [
        .toolStarted(call: testCall),
        .toolFinished(callID: "t-bash", ok: false, output: "npm ERR! Missing script: \"test\"", truncated: false),
    ]

    static let toolPlan: [AgentStreamEvent.Payload] = [
        .toolStarted(call: planCall),
        .toolFinished(callID: "t-plan", ok: true, output: nil, truncated: false),
    ]

    static let toolAwaitingApproval: [AgentStreamEvent.Payload] = [
        .toolStarted(call: testCall),
        .approvalRequested(approvalID: "a1", call: testCall, reason: bashAskReason),
    ]

    static let toolDenied: [AgentStreamEvent.Payload] = toolAwaitingApproval + [
        .approvalResolved(approvalID: "a1", decision: .deny),
    ]

    static let subagent: [AgentStreamEvent.Payload] = [
        .toolStarted(call: taskCall),
        .child(parentCallID: "t-task", event: .toolStarted(call: readCall)),
        .child(parentCallID: "t-task", event: .toolFinished(callID: "t-read", ok: true, output: nil, truncated: false)),
        .child(parentCallID: "t-task", event: .textFinal(text: "Three routes show a total: the cart, checkout and the receipt email.")),
    ]

    static let notice: [AgentStreamEvent.Payload] = [.notice(text: "Context was compacted to fit the window.")]

    static let failure: [AgentStreamEvent.Payload] = [.failure(message: "The CLI stopped responding. Send the message again to retry.")]

    static let summaryDone: [AgentStreamEvent.Payload] = [
        .turnFinished(summary: AgentTurnSummary(ok: true, costUSD: 0.0412, inputTokens: 21_300, outputTokens: 3_900, duration: 84, model: "claude-opus-5-5")),
    ]

    static let summaryStopped: [AgentStreamEvent.Payload] = [
        .turnFinished(summary: AgentTurnSummary(ok: true, stopped: true, duration: 12)),
    ]

    static let summaryFailed: [AgentStreamEvent.Payload] = [
        .turnFinished(summary: AgentTurnSummary(ok: false, duration: 9)),
    ]

    /// A whole turn, in the order the Mac would send it.
    static let finishedTurn: [AgentStreamEvent.Payload] = [
        .userPrompt(text: "Give orders over $100 a 10% discount and add a test for it."),
        .turnStarted,
        .toolStarted(call: readCall),
        .toolFinished(callID: "t-read", ok: true, output: nil, truncated: false),
        .textFinal(text: "Totals are computed in one place, `sumOf`, so the discount belongs there."),
        .toolStarted(call: planCall),
        .toolFinished(callID: "t-plan", ok: true, output: nil, truncated: false),
    ] + toolEdit + [
        .textFinal(text: "The discount is in and covered by two new cases. Running the suite to confirm."),
    ] + toolDoneWithOutput + [
        .turnFinished(summary: AgentTurnSummary(ok: true, costUSD: 0.0412, inputTokens: 21_300, outputTokens: 3_900, duration: 84)),
    ]

    // MARK: Building blocks

    /// The transcript item a payload sequence leaves at its end.
    static func item(_ payloads: [AgentStreamEvent.Payload]) -> AgentTranscriptItem {
        var transcript = AgentTranscript()
        for payload in payloads { transcript.apply(payload) }
        return transcript.items.last ?? .notice(id: UUID(), text: "")
    }

    /// The approval a payload sequence leaves open, as the chat screen would hand it to the sheet.
    static func pendingApproval(_ call: AgentToolCall, reason: String?) -> AgentApproval? {
        var transcript = AgentTranscript()
        transcript.apply(.approvalRequested(approvalID: "a1", call: call, reason: reason))
        return transcript.pendingApprovals.first
    }

    /// The tool a payload sequence leaves at its end, for the cards that draw one tool.
    static func tool(_ payloads: [AgentStreamEvent.Payload]) -> AgentToolItem? {
        if case .tool(_, let tool) = item(payloads) { return tool }
        return nil
    }

    static func listing(_ entries: [(name: String, folder: Bool)]) -> RemoteDirectory {
        RemoteDirectory(
            entries: entries.map { entry in
                RemoteDirectoryEntry(
                    name: entry.name, isDirectory: entry.folder, isSymlink: false,
                    size: entry.folder ? 0 : 2_048, permissions: entry.folder ? "drwxr-xr-x" : "-rw-r--r--", modified: nil
                )
            },
            isTruncated: false
        )
    }

    static func session(
        title: String = "Claude Code · orders-service",
        state: AgentSessionState = .idle,
        permissionMode: AgentPermissionMode? = .manual,
        usage: AgentUsage? = nil,
        payloads: [AgentStreamEvent.Payload] = []
    ) -> RemoteAgentSession {
        let info = AgentSessionInfo(
            id: UUID(),
            agentID: "claude",
            title: title,
            directory: "/Users/demo/orders-service",
            state: state,
            lastIndex: 0,
            model: "claude-opus-5-5",
            permissionMode: permissionMode,
            permissionModes: [.manual, .acceptEdits, .auto],
            usage: usage,
            createdAt: .now - 600
        )
        var session = RemoteAgentSession(info)
        for payload in payloads { session.transcript.apply(payload) }
        session.isLoaded = true
        return session
    }

    static let usage = AgentUsage(
        contextUsedTokens: 38_400, contextWindowTokens: 200_000,
        inputTokens: 21_300, cachedTokens: 96_000, outputTokens: 3_900, costUSD: 0.41,
        limits: [AgentUsageLimit(label: "5 hours", usedFraction: 0.28, resetsAt: .now + 3 * 3_600)]
    )

    static let nearLimitUsage = AgentUsage(
        contextUsedTokens: 178_000, contextWindowTokens: 200_000,
        inputTokens: 402_000, cachedTokens: 1_200_000, outputTokens: 54_000, costUSD: 6.8,
        limits: [AgentUsageLimit(label: "5 hours", usedFraction: 0.96, resetsAt: .now + 40 * 60)]
    )
}

extension View {
    /// The chat's backdrop around a preview, so white text reads as it does in the app.
    func agentPreviewCanvas() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ColorPalette.backdrop)
    }
}
#endif
