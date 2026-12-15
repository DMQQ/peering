import PeeringKit
import SwiftUI

/// What to do next after a turn that changed the project, as chips over the composer. The row closes once one is chosen.
struct AgentFollowUpBar: View {
    let suggestions: [AgentFollowUps.Suggestion]
    let choose: (AgentFollowUps.Suggestion) -> Void
    /// The "Watch on Mac" chip, first in the row, when a finished turn offers it.
    var watchOnMac: (() -> Void)?

    private var titles: [String] {
        (watchOnMac == nil ? [] : [String(localized: "Watch on Mac")]) + suggestions.map(Self.title)
    }

    private var symbols: [String] {
        (watchOnMac == nil ? [] : ["play.display"]) + suggestions.map(Self.symbol)
    }

    /// The row a chip was chosen from; a new set of suggestions is a new row, open again.
    @State private var chosenFrom: [String]?

    /// True when the chips sit in the option chips' own scrolling row, so the two are one line of the tray and not two.
    var embedded = false

    var body: some View {
        if chosenFrom != titles {
            if embedded {
                chips
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    chips.padding(.horizontal, AgentChatScreen.trayInset)
                }
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Button { pick(index) } label: { chip(title, symbol: symbols[index]) }
                    .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
            }
        }
    }

    /// The option chips' outline and size, so suggestions read as part of the same tray; the white glyph marks them as actions rather than settings.
    private func chip(_ title: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
            Text(verbatim: title)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 12)
        .frame(height: ChatChips.height)
        .background(.white.opacity(0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
        .contentShape(Capsule())
    }

    private func pick(_ index: Int) {
        withAnimation(Motion.settle) { chosenFrom = titles }
        if let watchOnMac {
            if index == 0 { watchOnMac() } else { choose(suggestions[index - 1]) }
        } else {
            choose(suggestions[index])
        }
    }

    private static func title(_ suggestion: AgentFollowUps.Suggestion) -> String {
        switch suggestion {
        case .reviewChanges: String(localized: "Review changes")
        case .runTests: String(localized: "Run the tests")
        case .summarizeChanges: String(localized: "Summarize changes")
        }
    }

    private static func symbol(_ suggestion: AgentFollowUps.Suggestion) -> String {
        switch suggestion {
        case .reviewChanges: "doc.badge.gearshape"
        case .runTests: "checkmark.seal"
        case .summarizeChanges: "text.alignleft"
        }
    }
}

#if DEBUG
#Preview("Three suggestions after an edit") {
    AgentFollowUpBar(suggestions: [.reviewChanges, .runTests, .summarizeChanges], choose: { _ in })
        .agentPreviewCanvas()
}

#Preview("Watch on Mac first") {
    AgentFollowUpBar(suggestions: [.reviewChanges], choose: { _ in }, watchOnMac: {})
        .agentPreviewCanvas()
}
#endif
