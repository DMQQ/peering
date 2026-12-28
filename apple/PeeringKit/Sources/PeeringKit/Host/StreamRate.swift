import RemoteCore

/// How fast the picture may go: what the client asked for, which transport carries it, and what the link is measured to take.
///
/// Pure. The caller holds its own lock around each call and applies the figures outside it.
public struct StreamRate<Link: Hashable & Sendable>: Sendable {
    /// The client's own cap, before the lane's ceiling is applied. Nil until it has asked.
    public private(set) var requestedFramesPerSecond: Int?
    public private(set) var transport: VideoTransport = .primary
    private var requestedBitrateKbps = 0
    /// Over QUIC, the bitrate the link is measured to carry; nil otherwise.
    private var linkCapKbps: Int?
    private var governor: QuicRateGovernor?
    private var governedLink: Link?

    public init() {}

    // MARK: - What the client asked for

    public mutating func asked(framesPerSecond: Int) {
        requestedFramesPerSecond = framesPerSecond
    }

    public mutating func asked(bitrateKbps: Int) {
        requestedBitrateKbps = bitrateKbps
    }

    public mutating func use(_ transport: VideoTransport) {
        self.transport = transport
    }

    /// For an audience that has ended or paused. What the link was measured to carry is the link's, and stays.
    public mutating func forgetClientChoice() {
        transport = .primary
        requestedBitrateKbps = 0
        requestedFramesPerSecond = nil
    }

    /// The client's ceiling, before the link's measurement is applied.
    public var askedBitrateKbps: Int {
        requestedBitrateKbps > 0 ? requestedBitrateKbps : VideoFallbackPolicy.preferredTransportBitrateKbps
    }

    /// The client's choice, under the link's measurement when that counts, and under the control channel's ceiling while the picture travels there.
    public func bitrateKbps(countingLinkCap: Bool) -> Int {
        let asked = askedBitrateKbps
        let linked = countingLinkCap ? linkCapKbps.map { min(asked, $0) } ?? asked : asked
        guard transport == .control else { return linked }
        return min(linked, VideoFallbackPolicy.controlChannelBitrateKbps)
    }

    // MARK: - What the link carries

    /// Holds a new connection's first picture down until the link has been measured. False when a measurement is already in force.
    public mutating func capFirstPicture(at kbps: Int) -> Bool {
        guard governor == nil, linkCapKbps == nil else { return false }
        linkCapKbps = kbps
        return true
    }

    /// One reading of the link. The new cap when it changed, and always on a link's first reading.
    public mutating func govern(_ reading: QuicRateGovernor.Reading, on link: Link, startingKbps: Int, floorKbps: Int) -> Int? {
        // Per link: a governor left from the previous session skipped the new one's warm-up, and the relay's first keyframe sent it to the floor.
        let first = governor == nil || governedLink != link
        var current = (first ? nil : governor) ?? QuicRateGovernor(startingKbps: startingKbps, floorKbps: floorKbps)
        current.floorKbps = floorKbps
        defer {
            governor = current
            governedLink = link
        }
        let decided = current.decide(reading)
        guard decided != nil || first else { return nil }
        linkCapKbps = current.targetKbps
        return current.targetKbps
    }

    /// There is no link to measure. True when a measurement was in force, so the rate has to be applied again without it.
    public mutating func linkGone() -> Bool {
        defer {
            governor = nil
            governedLink = nil
            linkCapKbps = nil
        }
        return linkCapKbps != nil
    }

    /// The governed rate and how many readings made it, for the log.
    public var governed: (targetKbps: Int, decisionCount: Int)? {
        governor.map { ($0.targetKbps, $0.decisionCount) }
    }
}
