import Foundation

extension AgentTranscript {
    /// The last thing said, plain: a card is a glance at where the conversation stands.
    public var preview: String? {
        for item in items.reversed() {
            switch item {
            case .reply(_, let text), .user(_, let text):
                if let plain = Self.plain(text) { return plain }
            default:
                continue
            }
        }
        return nil
    }

    /// The newest items, oldest first, taken until their text reaches `characters` or there are `limit` of them, and always the newest one: what a small picture of the chat's end shows, without laying out rows that would be cut off above it.
    public func recentItems(characters budget: Int, limit: Int) -> [AgentTranscriptItem] {
        var taken = 0
        var spent = 0
        for item in items.reversed() {
            guard taken < limit, taken == 0 || spent < budget else { break }
            spent += Self.characterWeight(of: item)
            taken += 1
        }
        return Array(items.suffix(taken))
    }

    /// About as many characters of reply as the row is tall. Rows that open on a tap count at their closed size; `utf8.count` because `count` walks the whole text.
    private static func characterWeight(of item: AgentTranscriptItem) -> Int {
        switch item {
        case .user(_, let text), .reply(_, let text), .notice(_, let text), .failure(_, let text): text.utf8.count
        case .tool, .thinking: 100
        case .summary: 60
        }
    }

    static func plain(_ text: String) -> String? {
        let plain = text
            .replacingOccurrences(of: "```", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "#", with: "")
            .split(whereSeparator: \.isNewline)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return plain.isEmpty ? nil : String(plain.prefix(140))
    }
}
