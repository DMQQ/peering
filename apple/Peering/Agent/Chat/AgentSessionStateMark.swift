import RemoteCore
import SwiftUI

/// The small glyph that says what a chat is doing: working, waiting on the person, failed or quiet.
struct AgentSessionStateMark: View {
    let state: AgentSessionState

    var body: some View {
        switch state {
        case .working:
            Image(systemName: "sparkles")
                .foregroundStyle(.white.opacity(0.8))
                .symbolEffect(.variableColor.iterative.reversing)
                .font(.system(size: 11, weight: .semibold))
        case .awaitingApproval:
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(ColorPalette.caution)
                .symbolEffect(.pulse)
                .font(.system(size: 11, weight: .semibold))
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(ColorPalette.danger)
                .font(.system(size: 11, weight: .semibold))
        case .idle, .exited:
            Image(systemName: "sparkles")
                .foregroundStyle(.secondary)
                .font(.system(size: 11, weight: .semibold))
        }
    }
}
