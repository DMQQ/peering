/// The Connect screen's one list of Macs: paired and nearby together, the readiest first.
public enum MacList {
    public struct Entry: Equatable, Identifiable, Sendable {
        public let hostID: String
        public let isPaired: Bool

        public var id: String { hostID }
    }

    public static func ordered(paired: [String], nearby: [String], active: String?, reachable: Set<String>) -> [Entry] {
        let known = Set(paired)
        let up = paired.filter { $0 != active && reachable.contains($0) }
        let away = paired.filter { $0 != active && !reachable.contains($0) }
        let open = paired.filter { $0 == active }
        let new = nearby.filter { !known.contains($0) }
        return (open + up).map { Entry(hostID: $0, isPaired: true) }
            + new.map { Entry(hostID: $0, isPaired: false) }
            + away.map { Entry(hostID: $0, isPaired: true) }
    }

    /// How many of the Macs found on the network have a card. Counted off the cards, so the line under the list cannot name a Mac the list does not draw.
    public static func foundNearby(_ nearby: [String], among entries: [Entry]) -> Int {
        Set(nearby).intersection(entries.map(\.hostID)).count
    }
}
