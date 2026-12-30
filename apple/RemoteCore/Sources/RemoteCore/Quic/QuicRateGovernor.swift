import Foundation

/// Sets the picture's bitrate from what QUIC measures, so the stream never asks more of a link than it carries. A queue of picture datagrams waiting in quiche is the sign the bitrate is above the path: then it drops at once to below what was actually delivered. With no queue it climbs back gradually toward the ceiling the user chose.
public struct QuicRateGovernor: Sendable, Equatable {
    /// Low enough for a link that carries a few hundred kilobits: at 1 Mbit/s a relayed session through a congested network queued seconds of picture and was redialled in a loop.
    public static let floorKbps = 400
    /// A path both devices share carries a desktop at this rate or better, so a cut there bottomed out at 400 kbps and left the picture smeared for a minute.
    public static let sharedNetworkFloorKbps = 3_000
    /// Waiting datagrams worth more than this much sending time count as a queue.
    static let queueTolerance: Duration = .milliseconds(40)
    /// Fraction of the measured delivery rate the picture is allowed after a queue.
    static let backoffShare = 0.7
    /// Growth per decision while the path keeps up and nothing better is known.
    static let climb = 1.08
    /// Share of the congestion controller's capacity estimate the picture may jump to at once when the path is clear.
    static let estimateShare = 0.6
    /// Decisions at the start during which a backlog is ignored: the first keyframe always queues, and read as congestion it sent the bitrate to the floor.
    static let warmUpDecisions = 3
    /// Round trip above the path's minimum by more than this means a buffer somewhere on the path is filling: the Mac's own queue stays empty while a phone network's grows.
    static let networkQueueTolerance: Duration = .milliseconds(50)
    /// A smaller queue than the tolerance still counts when it grew on this many decisions running: the trend, not the size, is the early sign.
    static let risingDecisionsToBackOff = 2
    static let swollenDecisionsToCut = 2
    static let risingQueueFloor: Duration = .milliseconds(30)
    static let risingStep: Duration = .milliseconds(10)
    /// The deepest cut a queue buys, and the gentlest. Within the range the cut follows how far the round trip swelled, so a queue of 350 ms drains instead of lingering.
    static let deepestCut = 0.5
    static let gentlestCut = 0.85
    /// Decisions after a cut with no climb, so the queue it left can drain before the next probe.
    static let holdDecisions = 4
    /// Where congestion hit, as a share of the rate it hit at; the climb is slow from here to the knee's expiry.
    static let kneeShare = 0.9
    static let kneeLifetimeDecisions = 40
    /// Growth per decision above the knee.
    static let cautiousClimb = 1.03
    /// While the round trip stays swollen the climb is withheld, but a rate far below the ceiling is probed upward this often: a swollen reading that outlives the stream's own queue otherwise pins the picture at the floor.
    static let probeEveryDecisions = 8
    /// A round trip swollen this many decisions running with nothing queued here, whatever the cuts, is not a queue the picture made: a phone's Wi-Fi idling on a trickle of picture answers late, which cut it to the floor and held it there while the late answers went on. Only a backlog cuts after that.
    static let lateAnswerDecisions = 8
    /// Decisions a rise in the delivered rate counts as proof of room. That rate is a windowed peak: one that stands still may name a capacity the link has lost, one that rises was carried just now.
    static let provenDecisions = 8
    private var provenKbps = 0
    private var provenRemaining = 0
    private var previousDeliveryRate: UInt64 = 0
    private var lateDecisions = 0
    private var decisions = 0
    private var previousQueueDelay: Duration = .zero
    private var risingDecisions = 0
    private var swollenDecisions = 0
    private var holdRemaining = 0
    private var kneeKbps: Int?
    private var decisionsSinceCut = 0
    private var swollenHolds = 0
    /// Follows the session when it changes path.
    public var floorKbps: Int

    public private(set) var targetKbps: Int
    public private(set) var decisionCount = 0

    /// `peerHost` is where the connection arrived from and `movedTo` the path it has moved to since. A session that began on the LAN never moves, so asking only for the latter let it starve to ``floorKbps``.
    public static func floor(peerHost: String?, movedTo: PathKind?) -> Int {
        let arrivedOnSharedNetwork = peerHost.map { AddressScope(host: $0) == .privateNetwork && !AddressScope.isInTailnetRange($0) } ?? false
        let shared = movedTo.map { $0 == .lan } ?? arrivedOnSharedNetwork
        return shared ? sharedNetworkFloorKbps : floorKbps
    }

    public init(startingKbps: Int, floorKbps: Int = QuicRateGovernor.floorKbps) {
        self.floorKbps = floorKbps
        targetKbps = max(floorKbps, startingKbps)
    }

    public struct Reading: Sendable {
        public var ceilingKbps: Int
        public var backlogBytes: Int
        public var deliveryRateBytesPerSecond: UInt64
        public var bandwidthBytesPerSecond: UInt64
        public var roundTrip: Duration
        public var minimumRoundTrip: Duration

        public init(ceilingKbps: Int, backlogBytes: Int, deliveryRateBytesPerSecond: UInt64, bandwidthBytesPerSecond: UInt64, roundTrip: Duration = .zero, minimumRoundTrip: Duration = .zero) {
            self.ceilingKbps = ceilingKbps
            self.backlogBytes = backlogBytes
            self.deliveryRateBytesPerSecond = deliveryRateBytesPerSecond
            self.bandwidthBytesPerSecond = bandwidthBytesPerSecond
            self.roundTrip = roundTrip
            self.minimumRoundTrip = minimumRoundTrip
        }

        var networkQueueDelay: Duration { max(.zero, roundTrip - minimumRoundTrip) }
    }

    /// One decision. Returns the new target when it changed enough to be worth telling the encoder.
    public mutating func decide(_ reading: Reading) -> Int? {
        let ceiling = max(floorKbps, reading.ceilingKbps)
        let pathBytesPerSecond = max(reading.bandwidthBytesPerSecond, reading.deliveryRateBytesPerSecond)
        let tolerated = Double(pathBytesPerSecond) * Self.queueTolerance.seconds
        decisions += 1
        decisionCount = decisions
        noteProvenCapacity(reading)
        let backlogged = reading.backlogBytes > max(16_384, Int(tolerated))
        let swelling = reading.minimumRoundTrip > .zero && reading.networkQueueDelay > max(Self.networkQueueTolerance, reading.minimumRoundTrip / 2)
        lateDecisions = swelling && !backlogged ? lateDecisions + 1 : 0
        let lateAnswers = lateDecisions >= Self.lateAnswerDecisions
        // The cuts that came first were not about capacity either, so the knee they set would slow the climb back for nothing.
        if lateAnswers { kneeKbps = nil }
        let swollen = swelling && !lateAnswers
        swollenDecisions = swollen ? swollenDecisions + 1 : 0
        // Two decisions running, not one: a keyframe's own burst swells a single round trip, and cutting on it halved the rate to the floor after every keyframe, where the next keyframe no longer fit.
        let networkQueued = swollenDecisions >= Self.swollenDecisionsToCut
        let warmingUp = decisions <= Self.warmUpDecisions
        let rising = noteQueueTrend(reading) && !lateAnswers
        let queued = !warmingUp && (backlogged || networkQueued || rising)

        var next: Int
        if queued {
            next = cut(reading)
        } else if swollen, !warmingUp {
            // Not yet a queue, but no reason to climb into one either.
            next = targetKbps
        } else if holdRemaining > 0 {
            holdRemaining -= 1
            next = targetKbps
        } else {
            next = climbed(reading, warmingUp: warmingUp)
        }
        let previous = targetKbps
        let pushedBack = queued || swollen
        swollenHolds = pushedBack && !warmingUp ? swollenHolds + 1 : 0
        // A queue that outlives the cuts is not the stream's own: with the rate already far below the ceiling, probe upward rather than sit at the floor.
        if pushedBack, !warmingUp, swollenHolds % Self.probeEveryDecisions == 0, previous * 2 < ceiling {
            next = max(next, Int(Double(previous) * Self.climb) + 100)
        }
        targetKbps = min(ceiling, max(floorKbps, next))
        // Small steps are not worth reconfiguring the encoder for.
        return abs(targetKbps - previous) * 20 >= previous ? targetKbps : nil
    }

    /// True once the queue has grown on enough decisions running to be called a trend.
    private mutating func noteQueueTrend(_ reading: Reading) -> Bool {
        let delay = reading.minimumRoundTrip > .zero ? reading.networkQueueDelay : .zero
        defer { previousQueueDelay = delay }
        let growing = delay > Self.risingQueueFloor && delay - previousQueueDelay > Self.risingStep
        risingDecisions = growing ? risingDecisions + 1 : 0
        return risingDecisions >= Self.risingDecisionsToBackOff
    }

    /// A relayed session's first keyframes swelled the round trip while the link delivered 4, 5, then 7 Mbit/s: four cuts running left the picture at 400 kbps, with a knee to match that held it there for half a minute.
    private mutating func noteProvenCapacity(_ reading: Reading) {
        defer { previousDeliveryRate = reading.deliveryRateBytesPerSecond }
        guard previousDeliveryRate > 0, reading.deliveryRateBytesPerSecond > previousDeliveryRate else {
            provenRemaining = max(0, provenRemaining - 1)
            if provenRemaining == 0 { provenKbps = 0 }
            return
        }
        provenKbps = Int(Double(reading.deliveryRateBytesPerSecond) * 8 / 1000 * Self.estimateShare)
        provenRemaining = Self.provenDecisions
        if let kneeKbps { self.kneeKbps = max(kneeKbps, provenKbps) }
    }

    /// Below what the link delivered and by how far the round trip swelled. `delivery_rate` is a windowed peak, so on a link that just got worse it still names the old capacity: the share of the round trip alone brings a deep queue down.
    private mutating func cut(_ reading: Reading) -> Int {
        kneeKbps = max(Int(Double(targetKbps) * Self.kneeShare), provenKbps)
        decisionsSinceCut = 0
        holdRemaining = Self.holdDecisions
        risingDecisions = 0
        swollenDecisions = 0
        var share = Self.gentlestCut
        if reading.minimumRoundTrip > .zero, reading.roundTrip > reading.minimumRoundTrip {
            share = min(Self.gentlestCut, max(Self.deepestCut, reading.minimumRoundTrip.seconds / reading.roundTrip.seconds))
        }
        let delivered = Int(Double(reading.deliveryRateBytesPerSecond) * 8 / 1000 * Self.backoffShare)
        let measuredCap = delivered > 0 ? delivered : targetKbps / 2
        return max(floorKbps, min(targetKbps, provenKbps), min(Int(Double(targetKbps) * share), measuredCap))
    }

    private mutating func climbed(_ reading: Reading, warmingUp: Bool) -> Int {
        decisionsSinceCut += 1
        if decisionsSinceCut > Self.kneeLifetimeDecisions { kneeKbps = nil }
        // The capacity estimate lets a clear path be used within a second instead of climbing for fifteen.
        var estimate = Int(Double(reading.bandwidthBytesPerSecond) * 8 / 1000 * Self.estimateShare)
        // While a queue would be ignored, only a measurement raises the rate: a blind climb on a path never seen can flood it.
        var step = warmingUp ? targetKbps : Int(Double(targetKbps) * Self.climb) + 100
        if let kneeKbps {
            // The estimate is a windowed peak too, and jumping to it is how the last overload happened.
            estimate = min(estimate, kneeKbps)
            step = targetKbps < kneeKbps ? min(step, kneeKbps) : Int(Double(targetKbps) * Self.cautiousClimb) + 50
        }
        return max(step, estimate)
    }
}

extension Duration {
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
