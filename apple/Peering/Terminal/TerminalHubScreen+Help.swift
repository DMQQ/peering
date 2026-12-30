import SwiftUI

extension TerminalHubScreen {
    /// The help button in the bar's trailing corner. A real toolbar item: anything drawn above this view's own top edge gets no touches. On iOS 26 it is only the touch target, over the circle `helpMorph` draws, as glass of the bar's own could not stretch into the card.
    @ToolbarContentBuilder
    var helpButton: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing) {
                helpTarget {
                    Color.clear
                        .frame(width: 44, height: 44)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { helpMeasure.button = $0 }
                }
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) { helpTarget { Image(systemName: "questionmark") } }
        }
    }

    @ViewBuilder
    private func helpTarget(@ViewBuilder label: () -> some View) -> some View {
        if tab != .files {
            Button { withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) { guideIsOpen.toggle() } } label: {
                label().contentShape(Rectangle())
            }
            // The bar's own style insets the label, which put the touches off the circle.
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "How this page works"))
        }
    }

    private var drawsHelpCircle: Bool {
        if #available(iOS 26.0, *) { true } else { false }
    }

    /// The help button's glass and the guide it stretches into, at the top trailing corner.
    @ViewBuilder
    var helpMorph: some View {
        if tab != .files {
            MorphingGlassCard(
                isOpen: $guideIsOpen,
                anchor: .topTrailing,
                size: 44,
                showsButton: drawsHelpCircle,
                restingOffset: CGSize(width: 0, height: -46),
                accessibilityLabel: String(localized: "How this page works")
            ) {
                Image(systemName: "questionmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
            } card: {
                guideCard
            }
            .padding(.trailing, helpInset.width)
            // Up over the bar's button, as the glass stretches into the card only when the card opens where the circle was.
            .offset(y: helpInset.height)
            .task(id: barFrame.size) { await settleHelpInset() }
            // Closed, the bar's button is the one to be read out.
            .accessibilityHidden(!guideIsOpen)
        }
    }

    /// Read once the page has landed and kept: while the page is dragged back the bar moves its button apart from the page, and a circle that followed both shook from side to side.
    private func settleHelpInset() async {
        do { try await Task.sleep(for: Self.pushSettle) } catch { return }
        guard let inset = helpMeasure.inset(under: barFrame) else { return }
        HubHelpMeasure.lastInset = inset
        if helpInset != inset { helpInset = inset }
    }

    @ViewBuilder
    private var guideCard: some View {
        switch tab {
        case .agents: HubGuideCard.agents(isInline: false) { closeCards() }
        case .terminals: HubGuideCard.terminals(isInline: false) { closeCards() }
        case .files: EmptyView()
        }
    }

    /// The first time a page is seen its guide opens by itself, so it is found without a button being pressed.
    func openGuideIfUnseen() {
        guard !guideSeen(tab) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if !guideSeen(tab) { withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) { guideIsOpen = true } }
        }
    }

    func markGuideSeen() {
        switch tab {
        case .agents: agentsGuideSeen = true
        case .terminals: terminalsGuideSeen = true
        case .files: break
        }
    }

    private func guideSeen(_ page: HubTab) -> Bool {
        switch page {
        case .agents: agentsGuideSeen
        case .terminals: terminalsGuideSeen
        case .files: true
        }
    }
}
