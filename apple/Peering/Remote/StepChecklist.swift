import PeeringKit
import SwiftUI

/// Steps with the finished ones ticked, the one under way spinning, the rest faint. Connecting and reconnecting share it.
struct StepChecklist: View {
    struct Row: Equatable {
        let title: String
        let state: ReconnectChecklist.State
    }

    private static let stateChange = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.45)

    let rows: [Row]
    /// How many rows to keep room for, so a shorter list leaves the first rows where they are.
    let capacity: Int

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 12) {
                    mark(row.state)
                        .frame(width: 22, height: 22)
                        .id(row.state)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                    Text(row.title)
                        .font(.body.weight(row.state == .current ? .semibold : .regular))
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
        .frame(maxWidth: .infinity, minHeight: CGFloat(capacity) * 32 - 10, alignment: .topLeading)
        .animation(Self.stateChange, value: rows)
        .onAppear { appeared = true }
    }

    @ViewBuilder private func mark(_ state: ReconnectChecklist.State) -> some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.white.opacity(0.85))
        case .current:
            ProgressView().controlSize(.small).tint(.white)
        case .pending:
            Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1.5).padding(2)
        }
    }
}
