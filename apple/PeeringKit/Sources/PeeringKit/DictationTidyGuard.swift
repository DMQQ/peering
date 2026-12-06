import Foundation

/// Checks the on-device model's rewrite of a dictated sentence before it replaces what was heard. A small model sometimes answers the sentence instead of tidying it, or wraps it in quotes; what was heard is kept then.
public enum DictationTidyGuard {
    public static func accepted(heard: String, tidied: String) -> String {
        var result = tidied.trimmingCharacters(in: .whitespacesAndNewlines)
        for (open, close) in [("\"", "\""), ("“", "”"), ("'", "'")] where result.count > 1 && result.hasPrefix(open) && result.hasSuffix(close) {
            result = String(result.dropFirst().dropLast())
        }
        let heardLength = Double(heard.count)
        guard !result.isEmpty, heardLength > 0 else { return heard }
        // A tidy removes filler and adds punctuation: it never halves a sentence or grows it by half.
        let ratio = Double(result.count) / heardLength
        return (0.5...1.5).contains(ratio) ? result : heard
    }
}
