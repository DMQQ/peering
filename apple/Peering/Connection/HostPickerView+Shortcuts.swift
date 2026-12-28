import PeeringKit
import SwiftUI

extension HomeTab {
    /// Straight to one tab of that Mac's hub, without passing through its screen first. The one holding what was open last carries a dot and its name, and goes back to it.
    func macShortcuts(_ hostID: String) -> some View {
        let last = model.activityToResume.flatMap { $0.hostID == hostID ? $0 : nil }
        return HStack(spacing: 8) {
            ForEach(HubTab.allCases, id: \.self) { tab in
                shortcut(tab, hostID: hostID, resuming: last.flatMap { $0.kind.tab == tab ? $0 : nil })
            }
        }
        .padding(12)
    }

    private func shortcut(_ tab: HubTab, hostID: String, resuming: LastActivity?) -> some View {
        Button {
            if let resuming {
                model.resume(resuming)
            } else {
                model.openTools(hostID: hostID, tab: tab)
            }
        } label: {
            VStack(spacing: 1) {
                Label(tab.title, systemImage: tab.symbol)
                if let resuming {
                    Text(resuming.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                }
            }
            // Three to a card: at the usual margin "Terminals" lost its end on a 375 point phone.
            .glassButton(height: 44, sideMargin: 8)
            .overlay(alignment: .topTrailing) {
                if resuming != nil {
                    StatusDot(tint: ColorPalette.accent, size: 9)
                        .padding(5)
                }
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.96))
        .disabled(model.isBusy && model.currentHostID != hostID)
        .accessibilityLabel(Text(verbatim: "\(resuming.map { String(localized: "Resume \($0.title)") } ?? tab.title), \(model.macName(hostID: hostID))"))
        .accessibilityInputLabels([tab.title])
        .accessibilityIdentifier(resuming == nil ? "shortcut-\(tab.rawValue)" : "resume-last")
    }
}

private extension LastActivity.Kind {
    var tab: HubTab { self == .chat ? .agents : .terminals }
}
