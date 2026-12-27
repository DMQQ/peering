import Foundation

/// The connections this Mac has had: the ones open now, and the last few that ended, newest first.
///
/// Pure. The host reads the two stored values, hands them in, and writes what each change gives back.
public struct HostSessionHistory: Sendable, Equatable {
    public static let maximumRecords = 20

    /// A connection that ended.
    public struct Record: Identifiable, Codable, Sendable, Equatable {
        public let id: UUID
        public let deviceName: String
        public let started: Date
        public let ended: Date
        public let bytes: Int

        public init(id: UUID = UUID(), deviceName: String, started: Date, ended: Date, bytes: Int) {
            self.id = id
            self.deviceName = deviceName
            self.started = started
            self.ended = ended
            self.bytes = bytes
        }
    }

    /// Stored as it goes: a session whose end never arrives (quit, crash, rebuild) is the one worth looking up.
    public struct Open: Codable, Sendable, Equatable {
        public var deviceName: String
        public var started: Date
        /// Cumulative and never reset, so the session cost is a later read minus this.
        public var bytesAtStart: Int
        /// Becomes the end time if no end ever arrives.
        public var lastSeen: Date
        public var bytes: Int

        public init(deviceName: String, started: Date, bytesAtStart: Int, lastSeen: Date, bytes: Int) {
            self.deviceName = deviceName
            self.started = started
            self.bytesAtStart = bytesAtStart
            self.lastSeen = lastSeen
            self.bytes = bytes
        }
    }

    /// What to store after a change. Nil leaves that stored value as it is.
    public struct Writes: Sendable, Equatable {
        public var records: [Record]?
        public var open: [String: Open]?

        public init(records: [Record]? = nil, open: [String: Open]? = nil) {
            self.records = records
            self.open = open
        }

        public var isEmpty: Bool { records == nil && open == nil }
    }

    public private(set) var records: [Record]
    public private(set) var open: [String: Open]

    /// False for a stored value this build could not read, which is another build's: it starts empty here and is never written, so that build finds it as it left it.
    public let storesRecords: Bool
    public let storesOpen: Bool

    /// Once per process: after it, anything open is a session of this run.
    private var hasAdoptedAbandoned = false

    public init(storedRecords: Data?, storedOpen: Data?) {
        let records = Self.read([Record].self, from: storedRecords)
        let open = Self.read([String: Open].self, from: storedOpen)
        self.records = Array((records.value ?? []).prefix(Self.maximumRecords))
        self.open = open.value ?? [:]
        storesRecords = records.readable
        storesOpen = open.readable
    }

    private static func read<Value: Decodable>(_ type: Value.Type, from data: Data?) -> (value: Value?, readable: Bool) {
        guard let data else { return (nil, true) }
        guard let value = try? JSONDecoder().decode(type, from: data) else { return (nil, false) }
        return (value, true)
    }

    /// Whatever is open when the first server of this run starts was left by the last process: each becomes a record ending when it was last seen. Returned oldest first, which is the order they went in, so the newest is on top.
    public mutating func adoptAbandoned() -> (adopted: [Open], writes: Writes) {
        guard !hasAdoptedAbandoned else { return ([], Writes()) }
        hasAdoptedAbandoned = true
        guard !open.isEmpty else { return ([], Writes()) }
        let abandoned = open.values.sorted { $0.started < $1.started }
        for session in abandoned {
            add(Record(deviceName: session.deviceName, started: session.started, ended: session.lastSeen, bytes: session.bytes))
        }
        open = [:]
        return (abandoned, writes(records: true, open: true))
    }

    /// `bytesSent` is the stream's running total, nil before anything was streamed.
    public mutating func begin(id: String, deviceName: String, at now: Date, bytesSent: Int?) -> Writes {
        open[id] = Open(deviceName: deviceName, started: now, bytesAtStart: bytesSent ?? 0, lastSeen: now, bytes: 0)
        return writes(open: true)
    }

    /// Moves what an abandoned session would end with up to now.
    public mutating func touch(at now: Date, bytesSent: Int) -> Writes {
        guard !open.isEmpty else { return Writes() }
        open = open.mapValues { session in
            var session = session
            session.lastSeen = now
            session.bytes = max(0, bytesSent - session.bytesAtStart)
            return session
        }
        return writes(open: true)
    }

    /// Nil when nothing was open for it. `bytesSent` nil means the stream is gone and nothing more was sent.
    public mutating func end(id: String, at now: Date, bytesSent: Int?) -> Writes? {
        guard let session = open.removeValue(forKey: id) else { return nil }
        let sent = bytesSent ?? session.bytesAtStart
        add(Record(deviceName: session.deviceName, started: session.started, ended: now, bytes: max(0, sent - session.bytesAtStart)))
        return writes(records: true, open: true)
    }

    private mutating func add(_ record: Record) {
        records.insert(record, at: 0)
        if records.count > Self.maximumRecords {
            records.removeLast(records.count - Self.maximumRecords)
        }
    }

    private func writes(records changedRecords: Bool = false, open changedOpen: Bool = false) -> Writes {
        Writes(
            records: changedRecords && storesRecords ? records : nil,
            open: changedOpen && storesOpen ? open : nil
        )
    }
}
