import PeeringKit
import RemoteCore
import SwiftUI

/// Shows the request an agent is waiting on. A sheet where the screen is tall. On a sideways phone a sheet has no detents and covered the whole chat, so there the request takes the composer's place under the transcript, which is what explains it.
/// Under and not beside: the chat's pane is the narrow half of a split screen there, and a column left the transcript no width at all.
struct AgentApprovalPresenter: ViewModifier {
    @Binding var answering: AgentApproval?
    /// The second argument puts the request aside from the card; nil in a sheet, which is dragged away.
    let request: (AgentApproval, (() -> Void)?) -> AgentApprovalSheet

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var standsInline: Bool { verticalSizeClass == .compact }

    /// `content` is the chat's bottom bar.
    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            if standsInline, let approval = answering {
                card(approval)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else {
                content.transition(.opacity)
            }
        }
        .animation(Motion.settle, value: standsInline ? answering?.id : nil)
        .sheet(item: sheetItem) { approval in
            request(approval, nil)
                .presentationDragIndicator(.visible)
                .formSheetBackground()
        }
    }

    /// A turn to landscape takes the sheet down without the request having been put aside, so only a sheet that is up may clear it.
    private var sheetItem: Binding<AgentApproval?> {
        Binding(
            get: { standsInline ? nil : answering },
            set: { if !standsInline { answering = $0 } }
        )
    }

    private func card(_ approval: AgentApproval) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return request(approval) { answering = nil }
            // Opaque under its tone, since the transcript scrolls beneath it. It waits on an answer, so the tone is the state blue.
            .background { shape.fill(ColorPalette.backdrop).overlay(shape.fill(ColorPalette.accent.opacity(0.22))) }
            .clipShape(shape)
            // The card has under half a sideways phone's height: past this size its first sentence filled it and the request itself scrolled out of sight.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("approval.inline")
    }
}

extension View {
    func presentsApproval(
        _ answering: Binding<AgentApproval?>,
        request: @escaping (AgentApproval, (() -> Void)?) -> AgentApprovalSheet
    ) -> some View {
        modifier(AgentApprovalPresenter(answering: answering, request: request))
    }
}
