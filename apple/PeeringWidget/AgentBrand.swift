import SwiftUI

/// Which agent a chat runs, told from the symbol the card already carries, so a pushed card needs nothing new on the wire.
///
/// The marks are a glyph on a colour of our choosing, not the vendors' logos.
struct AgentBrand {
    let name: String
    let symbol: String
    let color: Color

    /// The vendor's own icon, where the catalogue holds one, keyed by the glyph that stands for that agent.
    static func artwork(for symbol: String) -> String? {
        symbol == "asterisk" ? "AgentClaude" : nil
    }

    init(chatSymbol: String) {
        switch chatSymbol {
        case "sparkles": self.init(name: "Claude Code", symbol: "asterisk", color: Color(red: 0.85, green: 0.47, blue: 0.34))
        case "chevron.left.forwardslash.chevron.right": self.init(name: "Codex", symbol: chatSymbol, color: Color(red: 0.06, green: 0.64, blue: 0.50))
        case "curlybraces": self.init(name: "OpenCode", symbol: chatSymbol, color: Color(red: 0.42, green: 0.42, blue: 0.46))
        case "diamond": self.init(name: "Gemini CLI", symbol: "sparkle", color: Color(red: 0.28, green: 0.47, blue: 0.93))
        case "cursorarrow.rays": self.init(name: "Cursor", symbol: chatSymbol, color: Color(red: 0.30, green: 0.30, blue: 0.33))
        default: self.init(name: ActivityCard.fallbackName, symbol: chatSymbol, color: Color(red: 0.30, green: 0.30, blue: 0.33))
        }
    }

    private init(name: String, symbol: String, color: Color) {
        self.name = name
        self.symbol = symbol
        self.color = color
    }
}
