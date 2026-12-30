import SwiftUI

struct TerminalAgent: Identifiable, Hashable {
    let id: String
    let name: String
    let command: String
    let symbol: String
    let supportsChat: Bool
    /// No longer offered, and kept here for the name and mark of its old chats.
    var isDiscontinued = false

    /// What a new chat or terminal can be started with.
    static var offered: [TerminalAgent] { all.filter { !$0.isDiscontinued } }

    static let all: [TerminalAgent] = [
        TerminalAgent(id: "claude", name: "Claude Code", command: "claude", symbol: "sparkles", supportsChat: true),
        TerminalAgent(id: "codex", name: "Codex", command: "codex", symbol: "chevron.left.forwardslash.chevron.right", supportsChat: true),
        TerminalAgent(id: "opencode", name: "OpenCode", command: "opencode", symbol: "curlybraces", supportsChat: true),
        TerminalAgent(id: "hermes", name: "Hermes", command: "hermes", symbol: "paperplane", supportsChat: false),
        TerminalAgent(id: "gemini", name: "Gemini CLI", command: "gemini", symbol: "diamond", supportsChat: true, isDiscontinued: true),
        TerminalAgent(id: "cursor-agent", name: "Cursor", command: "cursor-agent", symbol: "cursorarrow.rays", supportsChat: true),
        TerminalAgent(id: "aider", name: "Aider", command: "aider", symbol: "wand.and.stars", supportsChat: false),
    ]
}
