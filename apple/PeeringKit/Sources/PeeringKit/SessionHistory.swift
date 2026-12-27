import Foundation

public struct ClientSessionRecord: Codable, Identifiable, Equatable {
    public enum Path: String, Codable {
        case lan = "LAN"
        case relay = "Relay"
        case direct = "Direct"

        /// Not what is stored: localizing the raw value would rename records already on the phone.
        public var name: String {
            switch self {
            case .lan: return String(localized: "LAN")
            case .relay: return String(localized: "Relay")
            case .direct: return String(localized: "Direct")
            }
        }
    }

    public let id: UUID
    public let hostID: String?
    public let hostName: String
    public let startedAt: Date
    public let endedAt: Date
    public let path: Path
    public let videoBytesReceived: Int64
    public let logs: [String]

    /// Not a ``Path`` case: the relay meters splice time whether or not the picture went around it, so a session that punched still counts as `.relay`. Defaulted, so older records decode as did-not-punch.
    public var usedDirectPath: Bool = false

    /// Times, not a total: a resumed session's span includes minutes the relay did not splice, and the relay's bucket turns over at the epoch day (`Relay/src/quota.rs`).
    public let connectedSegments: [DateInterval]

    public var connectedSeconds: TimeInterval {
        connectedSegments.reduce(0) { $0 + max(0, $1.duration) }
    }

    public var disconnectedSeconds: TimeInterval { max(0, duration - connectedSeconds) }

    /// Compared in whole seconds, where the screen prints, so two rows never read the same.
    public var wasInterrupted: Bool {
        Int(duration.rounded()) != Int(connectedSeconds.rounded())
    }

    /// A drop and a deliberate end arrive as the same phase; this decides whether the next connection continues the record (a drop) or starts a new one (user ended). Defaulted to true: nothing was merged in records written before this existed.
    public let endedDeliberately: Bool

    public var duration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }

    public init(
        id: UUID,
        hostID: String?,
        hostName: String,
        startedAt: Date,
        endedAt: Date,
        path: Path,
        videoBytesReceived: Int64,
        logs: [String],
        usedDirectPath: Bool = false,
        connectedSegments: [DateInterval]? = nil,
        endedDeliberately: Bool = false
    ) {
        self.id = id
        self.hostID = hostID
        self.hostName = hostName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.path = path
        self.videoBytesReceived = videoBytesReceived
        self.logs = logs
        self.usedDirectPath = usedDirectPath
        self.connectedSegments = connectedSegments ?? [.stretch(from: startedAt, to: endedAt)]
        self.endedDeliberately = endedDeliberately
    }

    private enum CodingKeys: String, CodingKey {
        case id, hostID, hostName, startedAt, endedAt, path, videoBytesReceived, logs
        case usedDirectPath, connectedSegments, endedDeliberately
    }

        private enum LegacyCodingKeys: String, CodingKey {
        case connectedSeconds
    }

    /// Hand-written: the synthesized decoder throws `keyNotFound` on older records, and ``SessionHistoryStore/load()`` would then empty the whole history after an update.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        hostID = try values.decodeIfPresent(String.self, forKey: .hostID)
        hostName = try values.decode(String.self, forKey: .hostName)
        let began: Date = try values.decode(Date.self, forKey: .startedAt)
        let ended: Date = try values.decode(Date.self, forKey: .endedAt)
        startedAt = began
        endedAt = ended
        path = try values.decode(Path.self, forKey: .path)
        videoBytesReceived = try values.decode(Int64.self, forKey: .videoBytesReceived)
        logs = try values.decode([String].self, forKey: .logs)
        usedDirectPath = try values.decodeIfPresent(Bool.self, forKey: .usedDirectPath) ?? false
        // Three shapes: no field (one stretch end to end), total only (seconds placed at the end of the span), or the times.
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        if let segments = try values.decodeIfPresent([DateInterval].self, forKey: .connectedSegments) {
            connectedSegments = segments
        } else if let total = try legacy.decodeIfPresent(TimeInterval.self, forKey: .connectedSeconds) {
            connectedSegments = [.stretch(from: ended.addingTimeInterval(-max(0, total)), to: ended)]
        } else {
            connectedSegments = [.stretch(from: began, to: ended)]
        }
        endedDeliberately = try values.decodeIfPresent(Bool.self, forKey: .endedDeliberately) ?? true
    }
}

extension DateInterval {
    /// The phone's clock is corrected mid-session, so a start can arrive after its own end; such an interval would subtract from the allowance.
    static func stretch(from start: Date, to end: Date) -> DateInterval {
        DateInterval(start: min(start, end), end: end)
    }
}

public enum SessionHistoryStore {
    private static let key = "Peering.sessionHistory"
    public static let visibleLimit = 25

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<[ClientSessionRecord]> {
        DefaultsSlot(key: key, defaults: defaults)
    }

    public static func load(from defaults: UserDefaults = .standard) -> [ClientSessionRecord] {
        guard let decoded = slot(in: defaults).load().value else { return [] }
        let kept = kept(decoded)
        if kept.count != decoded.count { save(kept, to: defaults) }
        return kept
    }

    public static func save(_ records: [ClientSessionRecord], to defaults: UserDefaults = .standard) {
        slot(in: defaults).saveOrLog(kept(records))
    }

    /// The relay reports the allowance left, so the phone's tally is only a fallback and the history can stay bounded.
    public static func kept(_ records: [ClientSessionRecord]) -> [ClientSessionRecord] {
        Array(records.prefix(visibleLimit))
    }
}

/// The twenty-sixth newer session removes the oldest record and its time and bytes, so these are not lifetime totals.
public struct SessionHistorySummary: Equatable, Sendable {
    public let sessionCount: Int
    public let connectedSeconds: TimeInterval
    public let videoBytes: Int64

    public init(records: [ClientSessionRecord]) {
        let visible = records.prefix(SessionHistoryStore.visibleLimit)
        sessionCount = visible.count
        connectedSeconds = visible.reduce(0) { $0 + $1.connectedSeconds }
        videoBytes = visible.reduce(0) { $0 + max(0, $1.videoBytesReceived) }
    }
}
