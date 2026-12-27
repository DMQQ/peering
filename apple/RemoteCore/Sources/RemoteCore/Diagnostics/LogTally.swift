/// Counts things that repeat many times a second and hands back one sentence an interval, with the counts, in place of a line for each.
public struct LogTally: Sendable {
    private let every: Duration
    private var lastSaid: ContinuousClock.Instant?
    /// In the order each name was first counted, so the sentence reads the same from one interval to the next.
    private var counts: [(name: String, count: Int)] = []

    public init(every: Duration) {
        self.every = every
    }

    /// Counts one `name`. Returns the sentence for everything counted since the last one when an interval has passed, and at once for the first, so the log shows when the repeating began.
    public mutating func note(_ name: String, at now: ContinuousClock.Instant = .now) -> String? {
        if let index = counts.firstIndex(where: { $0.name == name }) {
            counts[index].count += 1
        } else {
            counts.append((name, 1))
        }
        if let lastSaid, now - lastSaid < every { return nil }
        lastSaid = now
        return takeRest()
    }

    /// What was counted and not yet said, for the moment the repeating ends.
    public mutating func takeRest() -> String? {
        guard !counts.isEmpty else { return nil }
        defer { counts = [] }
        return counts.map { "\($0.name) \(Self.times($0.count))" }.joined(separator: ", ")
    }

    private static func times(_ count: Int) -> String {
        switch count {
        case 1: "once"
        case 2: "twice"
        default: "\(count) times"
        }
    }
}
