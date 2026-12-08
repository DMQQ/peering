import Foundation

/// Finds codes, links, addresses, paths and error lines in recognised screen text by rule, so the panel works with no model at all.
public enum ScreenTextExtractor {
    public static let maximumItems = 12

    public static func items(fromLines lines: [String]) -> [ScreenTextItem] {
        var found: [ScreenTextItem] = []
        var seen = Set<String>()
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            var candidates = links(in: trimmed) + emails(in: trimmed) + codes(in: trimmed) + paths(in: trimmed)
            if isError(trimmed) { candidates.append(ScreenTextItem(kind: .error, value: trimmed)) }
            for item in candidates where found.count < maximumItems && seen.insert(item.value.lowercased()).inserted {
                found.append(item)
            }
        }
        return found
    }

    /// 4 to 8 digits, optionally split once by a space or dash, standing alone: what sign-in codes look like. Years are left out.
    static func codes(in line: String) -> [ScreenTextItem] {
        matches(of: #"(?<![\w.:/-])(\d{3,4}[ -]\d{3,4}|\d{4,8})(?![\w.:/-])"#, in: line).compactMap { match in
            let digits = match.filter(\.isNumber)
            guard (4...8).contains(digits.count), !looksLikeYear(digits) else { return nil }
            return ScreenTextItem(kind: .code, value: digits)
        }
    }

    static func links(in line: String) -> [ScreenTextItem] {
        detect(.link, in: line).compactMap { result in
            guard let url = result.url, url.scheme != "mailto", let range = Range(result.range, in: line) else { return nil }
            return ScreenTextItem(kind: .link, value: String(line[range]))
        }
    }

    static func emails(in line: String) -> [ScreenTextItem] {
        matches(of: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, in: line).map { ScreenTextItem(kind: .email, value: $0) }
    }

    /// Absolute or home-relative, with at least two components, so a lone slash in prose is not a path.
    static func paths(in line: String) -> [ScreenTextItem] {
        matches(of: #"(?<![\w:/])(~|\.{1,2})?/[\w.@+-]+(/[\w.@+-]+)+/?"#, in: line).map { ScreenTextItem(kind: .path, value: $0) }
    }

    static func isError(_ line: String) -> Bool {
        guard (8...240).contains(line.count) else { return false }
        let lowered = line.lowercased()
        let markers = ["error", "failed", "fatal", "exception", "denied", "not found", "cannot ", "can't ", "panic", "traceback"]
        return markers.contains { lowered.contains($0) }
    }

    private static func looksLikeYear(_ digits: String) -> Bool {
        guard digits.count == 4, let value = Int(digits) else { return false }
        return (1900...2100).contains(value)
    }

    private static func matches(of pattern: String, in line: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(line.startIndex..., in: line)
        return expression.matches(in: line, range: range).compactMap { Range($0.range, in: line).map { String(line[$0]) } }
    }

    private static func detect(_ type: NSTextCheckingResult.CheckingType, in line: String) -> [NSTextCheckingResult] {
        guard let detector = try? NSDataDetector(types: type.rawValue) else { return [] }
        return detector.matches(in: line, range: NSRange(line.startIndex..., in: line))
    }
}
