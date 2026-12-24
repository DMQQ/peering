import SwiftUI

/// An agent's own logo where one ships, and its SF Symbol otherwise, keyed by ``TerminalAgent/symbol``.
struct AgentMark: View {
    /// `nil` for a chat whose agent is not known.
    let symbol: String?
    let size: CGFloat

    var body: some View {
        if let name = symbol.flatMap(AgentArtwork.asset) {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: symbol ?? "sparkles")
                .font(.system(size: size * 0.85, weight: .medium))
        }
    }
}
