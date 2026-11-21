import PeeringKit
import RemoteCore
import SwiftUI

struct AgentChatTranscript: View {
    let session: RemoteAgentSession
    @Binding var expandedTools: Set<UUID>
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
    /// How far each streaming reply has typed out, so a row rebuilt by scrolling picks up where it was. A plain reference, so recording progress every frame does not redraw the transcript.
    @State private var revealed = RevealProgress()
    /// Scrolling a transcript shorter than its viewport pushes the offset negative and snaps back, which reads as flicker.
    @State private var overflows = false
    /// Within a screen's worth of the first message, the one place the jump to the end is offered: partway down, the end is a short scroll away.
    @State private var nearTop = false
    /// A finger is on the transcript or it is still coasting. Following the stream then fights the person reading, so nothing scrolls on its own.
    @State private var userIsScrolling = false

    private func scrollToEnd(_ reader: ScrollViewProxy, animated: Bool = false) {
        guard overflows, !userIsScrolling else { return }
        if animated {
            withAnimation(Motion.settle) { reader.scrollTo("chat-end", anchor: .bottom) }
        } else {
            reader.scrollTo("chat-end", anchor: .bottom)
        }
    }

    /// Only the newest reply, and only if it arrived while this screen was open.
    private func streams(_ item: AgentTranscriptItem) -> Bool {
        guard let present, case .reply(let id, _) = item, !present.contains(id) else { return false }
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
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if session.transcript.truncatedAtFront {
                        Text("The start of this conversation is no longer on the Mac.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.45))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    ForEach(session.transcript.items) { item in
                        AgentTranscriptRow(
                            item: item,
                            expandedTools: $expandedTools,
                            canSend: canSend,
                            resend: resend,
                            cite: cite,
                            approval: approval(for: item),
                            review: review,
                            openSubagent: subagentOpener(for: item),
                            subagentSteps: subagent(for: item)?.items.count,
                            streams: streams(item),
                            onReveal: { if stickToBottom { scrollToEnd(reader) } },
                            revealedCount: revealed.counts[item.id] ?? 0,
                            onRevealProgress: { [revealed] in revealed.counts[item.id] = $0 }
                        )
                        .agentRowArrival()
                    }
                    ForEach(Array(queued.enumerated()), id: \.offset) { offset, text in
                        AgentQueuedRow(text: text, position: offset + 1, total: queued.count) { unqueue(offset) }
                            .agentRowArrival()
                    }
                    if session.transcript.state == .working {
                        AgentThinkingRow()
                            .transition(.opacity.combined(with: .offset(y: 8)))
                    }
                    if let failure = session.failure {
                        Text(HostWireText.localized(failure))
                            .font(.footnote)
                            .foregroundStyle(ColorPalette.danger)
                    }
                    Color.clear.frame(height: 1).id("chat-end")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .scrollsToTopDisabled()
                .animation(Motion.settle, value: session.transcript.items.count)
                .animation(Motion.settle, value: queued.count)
                .animation(Motion.settle, value: session.transcript.state == .working)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) {
                if overflows && nearTop {
                    Button {
                        stickToBottom = true
                        scrollToEnd(reader, animated: true)
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .glassSurface(in: Circle(), interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
                    .accessibilityLabel("Scroll to the latest message")
                    .padding(.bottom, 10)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .animation(Motion.tap, value: overflows && nearTop)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top < geometry.containerSize.height
            } action: { _, now in
                nearTop = now
            }
            // A chat opens at its latest message. Only the first layout: later growth is the manual stick-to-bottom below.
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height > geometry.containerSize.height
            } action: { _, now in
                overflows = now
                if now && stickToBottom && !userIsScrolling { reader.scrollTo("chat-end", anchor: .bottom) }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height
                    >= geometry.contentSize.height - 40
            } action: { _, atBottom in
                // Manual stick-to-bottom: a default scroll anchor fights a finger that has scrolled up.
                // Leaving the end counts only when the person did it: a reply growing below the viewport also reads as "not at the bottom", and letting go of the stream then would stop it following.
                if atBottom || userIsScrolling { stickToBottom = atBottom }
            }
            .onScrollPhaseChange { _, phase in
                userIsScrolling = phase == .interacting || phase == .decelerating
            }
            .onChange(of: session.transcript.items.count) { old, _ in
                revealed.keepOnly(session.transcript.items.map(\.id))
                // A conversation read back from the Mac arrives after the screen does: that first fill lands on its end, not its top, and without animating past the whole history.
                if old == 0 {
                    stickToBottom = true
                    scrollToEnd(reader)
                } else if stickToBottom {
                    scrollToEnd(reader, animated: true)
                }
            }
            .onAppear {
                present = Set(session.transcript.items.map(\.id))
                scrollToEnd(reader)
            }
            .onChange(of: session.id) { _, _ in
                revealed.keepOnly(session.transcript.items.map(\.id))
                present = Set(session.transcript.items.map(\.id))
                stickToBottom = true
                scrollToEnd(reader)
            }
        }
    }
}

@MainActor
private final class RevealProgress {
    var counts: [UUID: Int] = [:]

    func keepOnly(_ ids: [UUID]) {
        let present = Set(ids)
        counts = counts.filter { present.contains($0.key) }
    }
}
