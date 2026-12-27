/// What of a path's measurements is worth a heartbeat line when it moves: which path, whether it loses, queues or has slowed, and who is still heard. The counters and the round trip's jitter move every second and are left out, or every heartbeat would differ from the last.
struct PathHealth: Equatable, Sendable {
    let route: String
    let lostKilobytes: UInt64
    let hasBacklog: Bool
    let isSlow: Bool
    let hearsRelay: Bool
    let hearsElsewhere: Bool

    init(route: String, sample: QuicConnection.PathSample?, backlogBytes: Int, hearsRelay: Bool, hearsElsewhere: Bool) {
        self.route = route
        lostKilobytes = (sample?.lostBytes ?? 0) / 1024
        hasBacklog = backlogBytes > 0
        isSlow = sample.map { Self.isSlow(roundTrip: $0.roundTrip, floor: $0.minimumRoundTrip) } ?? false
        self.hearsRelay = hearsRelay
        self.hearsElsewhere = hearsElsewhere
    }

    /// Slow is twice the path's best round trip and a clear margin on top, so a few milliseconds of jitter on a fast LAN is not news.
    static func isSlow(roundTrip: Duration, floor: Duration) -> Bool {
        roundTrip > floor * 2 + .milliseconds(50)
    }
}
