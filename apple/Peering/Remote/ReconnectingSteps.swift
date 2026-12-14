import PeeringKit
import SwiftUI

/// The reconnect's own steps, finished ones ticked, the one under way breathing, the rest faint.
struct ReconnectingSteps: View {
    /// Five rows of 18 with 6 between.
    static let fullListHeight: CGFloat = 5 * 18 + 4 * 6

    private static let stateChange = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.45)

    let checklist: ReconnectChecklist
    @State private var appeared = false
    let attempt: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(checklist.rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 10) {
                    mark(row.state)
                        .frame(width: 18, height: 18)
                        .id(row.state)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                    Text(title(row))
                        .font(.subheadline.weight(row.state == .current ? .semibold : .regular))
                        .foregroundStyle(.white.opacity(row.state == .pending ? 0.4 : 0.95))
                        .contentTransition(.opacity)
                }
                // Each row arrives a beat after the one above it, once, when the list first appears.
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 6)
                .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5).delay(Double(index) * 0.06), value: appeared)
                .animation(Self.stateChange, value: row.state)
            }
        }
        // Room for the longest list, top aligned, so a shorter one leaves the first rows where they are.
        .frame(maxWidth: .infinity, minHeight: Self.fullListHeight, alignment: .topLeading)
        .animation(Self.stateChange, value: checklist)
        .onAppear { appeared = true }
    }

    @ViewBuilder private func mark(_ state: ReconnectChecklist.State) -> some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white.opacity(0.85))
        case .current:
            ProgressView().controlSize(.small).tint(.white)
        case .pending:
            Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1.5).padding(2)
        }
    }

    private func title(_ row: ReconnectChecklist.Row) -> String {
        switch row.step {
        case .linkLost: String(localized: "Connection lost")
        case .moveToRelay: String(localized: "Moving the session to Relay")
        case .waitForMac: String(localized: "Waiting for the Mac to answer")
        case .reachMac(let overRelay):
            switch (overRelay, row.state == .current && attempt > 1) {
            case (true?, true): String(localized: "Reaching the Mac over Relay, attempt \(attempt)")
            case (true?, false): String(localized: "Reaching the Mac over Relay")
            case (false?, true): String(localized: "Reaching the Mac on this network, attempt \(attempt)")
            case (false?, false): String(localized: "Reaching the Mac on this network")
            case (nil, true): String(localized: "Reaching the Mac, attempt \(attempt)")
            case (nil, false): String(localized: "Reaching the Mac")
            }
        case .secure: String(localized: "Securing the connection")
        case .resumePicture: String(localized: "Resuming the picture")
        }
    }
}
