import Foundation

public enum SpotlightRanking {
    private static let recentLimit = 8

    public static func sections(_ items: [SpotlightItem], query: String, recents: [String], limitPerKind: Int = 5) -> [SpotlightSection] {
        let needle = folded(query.trimmingCharacters(in: .whitespaces))
        if needle.isEmpty {
            let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let picked = recents.compactMap { byID[$0] }
            return picked.isEmpty ? [] : [SpotlightSection(kind: nil, items: picked)]
        }
        return SpotlightItem.Kind.allCases.compactMap { kind in
            let scored = items.enumerated().compactMap { offset, item -> (score: Int, offset: Int, item: SpotlightItem)? in
                guard item.kind == kind else { return nil }
                // The Mac has already matched its files, by rules this ranking does not know.
                guard let score = score(folded(item.title), needle) ?? (kind == .files ? 4 : nil) else { return nil }
                return (score, offset, item)
            }
            let best = scored.sorted { ($0.score, $0.offset) < ($1.score, $1.offset) }.prefix(limitPerKind).map(\.item)
            return best.isEmpty ? nil : SpotlightSection(kind: kind, items: Array(best))
        }
    }

    public static func recording(_ id: String, in recents: [String]) -> [String] {
        Array(([id] + recents.filter { $0 != id }).prefix(recentLimit))
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Lower is better: the start of the title, the start of a word, the initials, then anywhere.
    private static func score(_ title: String, _ needle: String) -> Int? {
        if title.hasPrefix(needle) { return 0 }
        let words = title.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(needle) }) { return 1 }
        if String(words.compactMap(\.first)).hasPrefix(needle) { return 2 }
        return title.contains(needle) ? 3 : nil
    }
}
