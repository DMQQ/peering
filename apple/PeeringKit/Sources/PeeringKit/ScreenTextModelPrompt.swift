import Foundation

/// What the on-device model is asked about screen text, and the guard on its answer: only text that is really on the screen survives, so nothing invented reaches the clipboard.
public enum ScreenTextModelPrompt {
    public static let instructions = """
        You read text captured from a computer screen. List up to four short pieces of it a person would want to copy \
        to their phone: things like a name, an amount, a reference number, a command or a key sentence. \
        Write one per line as: label | exact text. Copy the text exactly as it appears. Write nothing else.
        """

    public static let maximumCharacters = 3000
    public static let maximumItems = 4

    public static func prompt(lines: [String]) -> String {
        String(lines.joined(separator: "\n").prefix(maximumCharacters))
    }

    /// Lines of `label | text` whose text appears in what was read and is not already among `existing`.
    public static func accepted(_ answer: String, lines: [String], existing: [ScreenTextItem]) -> [ScreenTextItem] {
        let screen = lines.joined(separator: "\n").lowercased()
        var seen = Set(existing.map { $0.value.lowercased() })
        let items: [ScreenTextItem] = answer.split(whereSeparator: \.isNewline).compactMap { row in
            let parts = row.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, parts[1].count >= 2 else { return nil }
            let label = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "-*• "))
            let value = parts[1]
            guard !label.isEmpty, screen.contains(value.lowercased()), seen.insert(value.lowercased()).inserted else { return nil }
            return ScreenTextItem(kind: .other, value: value, label: String(label.prefix(24)))
        }
        return Array(items.prefix(maximumItems))
    }
}
