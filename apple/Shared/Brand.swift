import SwiftUI

/// The vendor's own logo for an agent, where one ships. Both targets compile this folder, so there is one table.
enum AgentArtwork {
    /// Keyed by the chat's symbol, and by the glyph a widget card draws for the same agent.
    static func asset(for symbol: String) -> String? {
        switch symbol {
        case "sparkles", "asterisk": "AgentClaude"
        case "diamond", "sparkle": "AgentGemini"
        case "chevron.left.forwardslash.chevron.right": "AgentCodex"
        case "curlybraces": "AgentOpenCode"
        default: nil
        }
    }
}


/// The colours the app and its widgets must agree on.
enum BrandColor {
    static let backdrop = Color(red: 0.04, green: 0.04, blue: 0.045)
    static let danger = Color(red: 0.98, green: 0.45, blue: 0.40)
}
