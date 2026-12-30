import Foundation

/// Sets how much parity a QUIC link carries from the loss its sender measures. A connection counts its lost bytes from its start, so the loss is read over the last few seconds.
public struct ParityGovernor<Link: Equatable & Sendable>: Sendable {
    /// Five seconds of readings at two a second.
    static var windowReadings: Int { 10 }
    /// About a hundred packets: over fewer, one lost packet reads as a lossy link.
    static var leastSentBytes: UInt64 { 120_000 }

    private struct Reading {
        let sent: UInt64
        let lost: UInt64
    }

    private var link: Link?
    private var peer: QuicAddress?
    private var readings: [Reading] = []
    private var group = VideoChunk.parityGroupSize

    public init() {}

    /// One reading of the link's running totals. The new group when it changed.
    public mutating func group(for sample: QuicConnection.PathSample, on link: Link) -> Int? {
        if self.link != link {
            self = ParityGovernor()
            self.link = link
        }
        // Another path has totals of its own.
        if peer != sample.peer {
            peer = sample.peer
            readings = []
        }
        readings.append(Reading(sent: sample.sentBytes, lost: sample.lostBytes))
        if readings.count > Self.windowReadings + 1 { readings.removeFirst() }
        guard let first = readings.first, sample.sentBytes >= first.sent + Self.leastSentBytes, sample.lostBytes >= first.lost else { return nil }

        let loss = Double(sample.lostBytes - first.lost) / Double(sample.sentBytes - first.sent)
        let wanted = ParityPolicy.group(forLoss: loss)
        // More protection at once, less only after a whole window has been clean.
        guard wanted < group || (wanted > group && readings.count > Self.windowReadings) else { return nil }
        group = wanted
        return wanted
    }
}
