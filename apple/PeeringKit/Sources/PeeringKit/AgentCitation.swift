import Foundation

/// A passage from the conversation put at the head of the next message as a Markdown quote, so it can be answered without being copied by hand. The composer holds it apart as a card; it joins the message only when sent.
public enum AgentCitation {
    private static let longest = 1_200

    /// The passage as it will be shown on the card and sent: trimmed and cut to the length a message may carry.
    public static func clipped(_ passage: String) -> String {
        let trimmed = passage.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > longest ? String(trimmed.prefix(longest)) + "…" : trimmed
    }

    /// The quote above the reply, as one Markdown message: the agent reads the quote the way it always did, and ``split(_:)`` finds it again to draw it as a card.
    public static func message(quote: String, reply: String) -> String {
        let passage = clipped(quote)
        guard !passage.isEmpty else { return reply }
        let block = passage.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.isEmpty ? ">" : "> \($0)" }
            .joined(separator: "\n")
        return block + "\n\n" + reply
    }

    /// A message with a block of `>` lines at its head, or at its foot where an earlier version of the app put it, comes apart into the passage and what was said about it.
    public static func split(_ message: String) -> (quote: String?, body: String) {
        let lines = message.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        func isQuoted(_ line: String) -> Bool { line.hasPrefix(">") }
        func dequoted(_ block: [String]) -> String {
            block.map { line in
                let rest = line.dropFirst()
                return String(rest.hasPrefix(" ") ? rest.dropFirst() : rest)
            }.joined(separator: "\n")
        }
        func rest(_ lines: ArraySlice<String>) -> String {
            lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let first = lines.first, isQuoted(first) {
            let end = lines.firstIndex { !isQuoted($0) } ?? lines.count
            return (dequoted(Array(lines[..<end])), rest(lines[end...]))
        }
        let trimmed = lines.reversed().drop { $0.trimmingCharacters(in: .whitespaces).isEmpty }.reversed() as [String]
        if let last = trimmed.last, isQuoted(last) {
            let start = (trimmed.lastIndex { !isQuoted($0) }).map { $0 + 1 } ?? 0
            return (dequoted(Array(trimmed[start...])), rest(trimmed[..<start]))
        }
        return (nil, message)
    }
}
