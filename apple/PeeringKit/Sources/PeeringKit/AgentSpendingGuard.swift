import Foundation
import RemoteCore

/// Whether a chat has gone past the cap the person set for it, and so whether its waiting messages may go on their own.
public enum AgentSpendingGuard {
    public enum Overrun: Equatable, Sendable {
        case cost(spentUSD: Double, capUSD: Double)
        case context(percent: Int, capPercent: Int)
    }

    /// Cost is checked first: money spent is the harder limit to undo. Nil with no cap or nothing reported to compare.
    public static func overrun(cap: AgentSpendingCap?, usage: AgentUsage?) -> Overrun? {
        guard let cap, let usage else { return nil }
        if let capUSD = cap.costUSD, let spent = usage.costUSD, spent >= capUSD {
            return .cost(spentUSD: spent, capUSD: capUSD)
        }
        if let capPercent = cap.contextPercent,
           let fraction = AgentContextMeter.fraction(used: usage.contextUsedTokens, window: usage.contextWindowTokens) {
            let percent = AgentContextMeter.percent(fraction)
            if percent >= capPercent { return .context(percent: percent, capPercent: capPercent) }
        }
        return nil
    }

    /// Past the cap, every waiting message needs the person: each one sent by hand moves the queue by one.
    public static func holdsQueue(cap: AgentSpendingCap?, usage: AgentUsage?) -> Bool {
        overrun(cap: cap, usage: usage) != nil
    }

    /// A cap typed in the phone's sheet, or nil when the field is empty or not a positive number.
    /// A mark that is not the locale's decimal one separates thousands when groups of three follow it ("1,000"), and is taken for the decimal mark otherwise ("2,5").
    public static func parsedCost(_ text: String, locale: Locale = .current) -> Double? {
        let trimmed = text.replacingOccurrences(of: "$", with: "").trimmingCharacters(in: .whitespaces)
        let halves = trimmed.components(separatedBy: locale.decimalSeparator ?? ".")
        guard halves.count <= 2, var whole = halves.first else { return nil }
        var fraction = halves.count == 2 ? halves[1] : ""

        let groups = whole.components(separatedBy: groupingMarks)
        if groups.count > 1, groups.dropFirst().allSatisfy({ $0.count == 3 }) {
            whole = groups.joined()
        } else if groups.count == 2, halves.count == 1 {
            (whole, fraction) = (groups[0], groups[1])
        }
        let digits = whole + fraction
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard let value = Double("\(whole).\(fraction)0"), value > 0, value.isFinite else { return nil }
        return value
    }

    private static let groupingMarks = CharacterSet(charactersIn: ".,'\u{2019}").union(.whitespaces)

    /// 1 to 100, or nil.
    public static func parsedPercent(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
        guard let value = Int(trimmed), (1 ... 100).contains(value) else { return nil }
        return value
    }
}
