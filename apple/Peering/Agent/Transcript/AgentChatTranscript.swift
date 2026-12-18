import PeeringKit
import RemoteCore
import SwiftUI

struct AgentChatTranscript: View {
    let session: RemoteAgentSession
    let expansion: ExpansionMemory
    @Binding var stickToBottom: Bool
    /// A running Codex turn cannot take another question.
    let canSend: Bool
    let queued: [String]
    let unqueue: (Int) -> Void
    let resend: (String) -> Void
    var cite: ((String) -> Void)?
    let review: (AgentApproval) -> Void
    let openSubagent: (String) -> Void

    /// What was already in the transcript when it appeared; nil until then, so a conversation being opened is never typed out.
    @State private var present: Set<UUID>?
    /// The Working row was tapped away; it stays away until the turn ends.
    @State private var hidesWorking = false
    @State private var window = TranscriptWindow()
    @State private var viewHeight: CGFloat = 0
    /// Only the newest reply, and only if it arrived while this screen was open.
    private func streams(_ item: AgentTranscriptItem) -> Bool {
        guard session.transcript.state == .working, let present, case .reply(let id, _) = item, !present.contains(id) else { return false }
        let lastReply = session.transcript.items.last { if case .reply = $0 { return true } else { return false } }
        return lastReply?.id == id
    }

    private func approval(for item: AgentTranscriptItem) -> AgentApproval? {
        guard case .tool(_, let tool) = item, case .awaitingApproval = tool.state else { return nil }
        return session.transcript.pendingApprovals.first { $0.call.id == tool.call.id }
    }

    private func subagent(for item: AgentTranscriptItem) -> AgentTranscript? {
        guard case .tool(_, let tool) = item else { return nil }
        return session.transcript.children[tool.call.id]
    }

    private func subagentOpener(for item: AgentTranscriptItem) -> (() -> Void)? {
        guard case .tool(_, let tool) = item, subagent(for: item) != nil else { return nil }
        return { openSubagent(tool.call.id) }
    }

    var body: some View {
        FollowScroll(
            AgentTranscriptEntry.entries(
                transcript: session.transcript,
                queued: queued,
                failure: session.failure,
                showsWorking: !hidesWorking,
                hidingOldest: window.hidden(of: session.transcript.items.count)
            ),
            isFollowing: $stickToBottom,
            alwaysFollow: \.isUserPrompt,
            style: Self.followStyle,
            row: { entry in row(entry) },
            onReachTop: window.hidden(of: session.transcript.items.count) > 0 ? { window.revealOlder(total: session.transcript.items.count) } : nil
        )
        .id(session.id)
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            // Once: a rotation or a keyboard must not move where the window starts under a reader.
            guard viewHeight == 0, height > 0 else { return }
            viewHeight = height
            window.fit(screenHeight: height, total: session.transcript.items.count)
        }
        .onAppear {
            present = Set(session.transcript.items.map(\.id))
        }
        .onChange(of: session.transcript.state) { _, state in
            if state != .working { hidesWorking = false }
        }
        .onChange(of: session.id) { _, _ in
            hidesWorking = false
            window = TranscriptWindow()
            if viewHeight > 0 { window.fit(screenHeight: viewHeight, total: session.transcript.items.count) }
            present = Set(session.transcript.items.map(\.id))
            stickToBottom = true
        }
    }

    private static let followStyle = FollowScrollStyle(
        label: .white.opacity(0.9),
        signal: .white,
        signalInk: .black,
        surface: .white.opacity(0.08),
        muted: .white.opacity(0.5),
        spacing: 10,
        horizontalPadding: 14,
        verticalPadding: 12,
        shortListsStartAtTop: true
    )

    @ViewBuilder
    private func row(_ entry: AgentTranscriptEntry) -> some View {
        switch entry {
        case .truncated:
            Text("The start of this conversation is no longer on the Mac.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))
                .frame(maxWidth: .infinity, alignment: .center)
        case .item(let item):
            AgentTranscriptRow(
                item: item,
                expansion: expansion,
                canSend: canSend,
                resend: resend,
                cite: cite,
                approval: approval(for: item),
                review: review,
                openSubagent: subagentOpener(for: item),
                subagentSteps: subagent(for: item)?.items.count,
                streams: streams(item)
            )
            .agentRowArrival()
        case .queued(let offset, let text, let total):
            AgentQueuedRow(text: text, position: offset + 1, total: total) { unqueue(offset) }
                .agentRowArrival()
        case .thinking:
            AgentThinkingRow()
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(Motion.settle) { hidesWorking = true } }
                .accessibilityAction(named: Text("Hide")) { hidesWorking = true }
                .transition(.opacity.combined(with: .offset(y: 8)))
        case .failure(let failure):
            Text(HostWireText.localized(failure))
                .font(.footnote)
                .foregroundStyle(ColorPalette.danger)
        }
    }
}

#if DEBUG
#Preview("Finished turn") {
    @Previewable @State var expanded = ExpansionMemory()
    @Previewable @State var stick = true
    AgentChatTranscript(
        session: AgentChatPreviewData.session(state: .idle, usage: AgentChatPreviewData.usage, payloads: AgentChatPreviewData.finishedTurn),
        expansion: expanded, stickToBottom: $stick, canSend: true, queued: [],
        unqueue: { _ in }, resend: { _ in }, review: { _ in }, openSubagent: { _ in }
    )
    .background(ColorPalette.backdrop)
}

#Preview("Working, reply arriving") {
    @Previewable @State var expanded = ExpansionMemory()
    @Previewable @State var stick = true
    AgentChatTranscript(
        session: AgentChatPreviewData.session(
            state: .working,
            payloads: [.userPrompt(text: "Give orders over $100 a 10% discount.")] + AgentChatPreviewData.thinking + AgentChatPreviewData.replyStreaming
        ),
        expansion: expanded, stickToBottom: $stick, canSend: false, queued: [],
        unqueue: { _ in }, resend: { _ in }, review: { _ in }, openSubagent: { _ in }
    )
    .background(ColorPalette.backdrop)
}

#Preview("Waiting on a command approval") {
    @Previewable @State var expanded = ExpansionMemory()
    @Previewable @State var stick = true
    AgentChatTranscript(
        session: AgentChatPreviewData.session(
            state: .awaitingApproval,
            payloads: [.userPrompt(text: "Get the orders service ready to ship."), .turnStarted] + AgentChatPreviewData.toolAwaitingApproval
        ),
        expansion: expanded, stickToBottom: $stick, canSend: true, queued: [],
        unqueue: { _ in }, resend: { _ in }, review: { _ in }, openSubagent: { _ in }
    )
    .background(ColorPalette.backdrop)
}

#Preview("Messages queued behind a turn") {
    @Previewable @State var expanded = ExpansionMemory()
    @Previewable @State var stick = true
    AgentChatTranscript(
        session: AgentChatPreviewData.session(state: .working, payloads: [.userPrompt(text: "Add the discount."), .turnStarted]),
        expansion: expanded, stickToBottom: $stick, canSend: true,
        queued: ["Then run the linter too.", "Summarise the change for the pull request."],
        unqueue: { _ in }, resend: { _ in }, review: { _ in }, openSubagent: { _ in }
    )
    .background(ColorPalette.backdrop)
}
#endif
