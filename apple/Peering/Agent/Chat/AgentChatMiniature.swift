import PeeringKit
import SwiftUI

/// The chat itself drawn small: the real transcript laid out at phone width and scaled down, so a card in the tab grid always looks like the chat it opens, with nothing to photograph and no timing to get wrong. Grown to the whole screen it is the chat at its own size.
struct AgentChatMiniature: View {
    let session: RemoteAgentSession
    /// Room left for the chat's own bars, so the transcript sits where it will when the real screen lands.
    var topInset: CGFloat = 12
    var bottomInset: CGFloat = 0

    @State private var expansion = ExpansionMemory()

    private static let designWidth: CGFloat = 393

    /// What the real screen shows: the transcript, or the start-of-chat page while nothing has been said.
    @ViewBuilder
    private var content: some View {
        if session.transcript.isEmpty {
            AgentEmptyChat(agent: TerminalAgent.all.first { $0.id == session.agentID }, session: session, pick: { _ in })
        } else {
            AgentChatTranscript(
                session: session,
                expansion: expansion,
                stickToBottom: .constant(true),
                canSend: false,
                queued: [],
                unqueue: { _ in },
                resend: { _ in },
                review: { _ in },
                openSubagent: { _ in }
            )
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / Self.designWidth
            content
            .padding(.top, topInset)
            .padding(.bottom, bottomInset)
            .frame(width: Self.designWidth, height: geometry.size.height / scale)
            .background(ColorPalette.backdrop)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
