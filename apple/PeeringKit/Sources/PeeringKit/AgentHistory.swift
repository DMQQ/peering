import Foundation

/// One time a terminal agent was started from this phone.
public struct AgentLaunch: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public let agentID: String
    public let date: Date
    public let macName: String
    /// The shell it ran in, known once the Mac has answered with one.
    public var terminalID: UUID?

    public init(id: UUID = UUID(), agentID: String, date: Date, macName: String, terminalID: UUID? = nil) {
        self.id = id
        self.agentID = agentID
        self.date = date
        self.macName = macName
        self.terminalID = terminalID
    }
}

/// The terminal agents started from this phone, newest first.
public enum AgentHistory {
    public static let key = "Peering.agentHistory"
    public static let limit = 50

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<[AgentLaunch]> {
        DefaultsSlot(key: key, defaults: defaults)
    }

    private static func newestFirst(_ entries: [AgentLaunch]) -> [AgentLaunch] {
        entries.sorted { $0.date > $1.date }
    }

    public static func load(from defaults: UserDefaults = .standard) -> [AgentLaunch] {
        newestFirst(slot(in: defaults).load().value ?? [])
    }

    public static func record(agentID: String, macName: String, at date: Date = .now, in defaults: UserDefaults = .standard) {
        place(AgentLaunch(agentID: agentID, date: date, macName: macName), in: defaults)
    }

    /// The same entry moved to the top with a new date, so a restart does not add a second row.
    public static func restart(_ entry: AgentLaunch, macName: String, at date: Date = .now, in defaults: UserDefaults = .standard) {
        place(AgentLaunch(id: entry.id, agentID: entry.agentID, date: date, macName: macName), in: defaults)
    }

    private static func place(_ launch: AgentLaunch, in defaults: UserDefaults) {
        slot(in: defaults).updateOrLog(from: []) { entries in
            entries = newestFirst(entries).filter { $0.id != launch.id }
            entries.insert(launch, at: 0)
            entries = Array(entries.prefix(limit))
        }
    }

    public static func clear(in defaults: UserDefaults = .standard) {
        slot(in: defaults).saveOrLog([])
    }

    public static func lastUsed(agentID: String, in entries: [AgentLaunch]) -> Date? {
        entries.first { $0.agentID == agentID }?.date
    }

    /// Writes only when a launch of that agent is on record: a history this build cannot read has none, and is left as it is.
    public static func attach(terminalID: UUID, toNewest agentID: String, in defaults: UserDefaults = .standard) {
        var entries = load(from: defaults)
        guard let index = entries.firstIndex(where: { $0.agentID == agentID }) else { return }
        entries[index].terminalID = terminalID
        slot(in: defaults).saveOrLog(entries)
    }
}
