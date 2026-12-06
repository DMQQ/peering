import Foundation

/// A reconnect continues the record a drop filed (same `id` and start, bytes and log carried), so the gap is all the span picks up. The record stays in the history meanwhile because iOS may kill the app before ``finishSessionHistory()`` runs. Only the newest record for the same Mac, not user-ended, on the same path: a record is metered by path and connected time together, so mixing LAN and relay minutes would mischarge.
public struct SessionContinuation: Equatable {
    public let id: UUID
    public let startedAt: Date
    public let connectedSegments: [DateInterval]
    public let videoBytesReceived: Int64
    public let logs: [String]

    /// Combined with OR: a session whose first half punched is a session it worked in.
    public let usedDirectPath: Bool

    public init(
        id: UUID,
        startedAt: Date,
        connectedSegments: [DateInterval] = [],
        videoBytesReceived: Int64 = 0,
        logs: [String] = [],
        usedDirectPath: Bool = false
    ) {
        self.id = id
        self.startedAt = startedAt
        self.connectedSegments = connectedSegments
        self.videoBytesReceived = videoBytesReceived
        self.logs = logs
        self.usedDirectPath = usedDirectPath
    }

    private init(_ record: ClientSessionRecord) {
        self.init(
            id: record.id,
            startedAt: record.startedAt,
            connectedSegments: record.connectedSegments,
            videoBytesReceived: record.videoBytesReceived,
            logs: record.logs,
            usedDirectPath: record.usedDirectPath
        )
    }

    /// History is newest first, so the first match is the newest, and a deliberate end stops the search rather than being looked past.
    public static func continued(
        in history: [ClientSessionRecord],
        hostID: String?,
        path: ClientSessionRecord.Path
    ) -> SessionContinuation? {
        // `nil == nil` would match every record from a session that never reached a handshake.
        guard let hostID else { return nil }
        guard let record = history.first(where: { $0.hostID == hostID }) else { return nil }
        guard !record.endedDeliberately, record.path == path else { return nil }
        return SessionContinuation(record)
    }

    /// Keeps the continuation's identity and start and adds the ending stretch; the span's start puts the gap on the row and keeps it out of the meter.
    public func filed(
        endedAt: Date,
        segmentStartedAt: Date,
        path: ClientSessionRecord.Path,
        hostID: String?,
        hostName: String,
        segmentBytes: Int64,
        logs: [String],
        usedDirectPath: Bool,
        endedDeliberately: Bool
    ) -> ClientSessionRecord {
        ClientSessionRecord(
            id: id,
            hostID: hostID,
            hostName: hostName,
            startedAt: startedAt,
            endedAt: endedAt,
            path: path,
            videoBytesReceived: videoBytesReceived + segmentBytes,
            logs: logs,
            usedDirectPath: usedDirectPath || self.usedDirectPath,
            connectedSegments: connectedSegments + [.stretch(from: segmentStartedAt, to: endedAt)],
            endedDeliberately: endedDeliberately
        )
    }
}
