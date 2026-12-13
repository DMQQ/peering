import Foundation

/// The host's running video counters at one moment. Two of them make an ``Interval``: what happened in between.
public struct HostVideoHealth: Sendable, Equatable {
    public var framesDelivered: Int
    public var idleSamples: Int
    public var framesEncoded: Int
    public var encoderDropped: Int
    public var framesSent: Int
    public var sendDropped: Int
    public var droppedAwaitingKeyframe: Int
    public var keyframesSent: Int
    public var bytesSent: Int

    public init(
        framesDelivered: Int, idleSamples: Int, framesEncoded: Int, encoderDropped: Int, framesSent: Int,
        sendDropped: Int, droppedAwaitingKeyframe: Int, keyframesSent: Int, bytesSent: Int
    ) {
        self.framesDelivered = framesDelivered
        self.idleSamples = idleSamples
        self.framesEncoded = framesEncoded
        self.encoderDropped = encoderDropped
        self.framesSent = framesSent
        self.sendDropped = sendDropped
        self.droppedAwaitingKeyframe = droppedAwaitingKeyframe
        self.keyframesSent = keyframesSent
        self.bytesSent = bytesSent
    }

    /// The counts over one interval, and the send rate.
    public struct Interval: Sendable, Equatable {
        public var counts: HostVideoHealth
        public var kilobitsPerSecond: Int
        public var seconds: Int
    }

    /// The shortest span a rate is divided by, so two samples taken together cannot make an absurd rate.
    static let shortestSpan: Duration = .seconds(1)

    /// A counter that went backwards was reset by a new encoder or stream, so its value now is all of the interval it can speak for.
    public func interval(since earlier: HostVideoHealth, over span: Duration) -> Interval {
        func delta(_ now: Int, _ before: Int) -> Int { now >= before ? now - before : now }
        let counts = HostVideoHealth(
            framesDelivered: delta(framesDelivered, earlier.framesDelivered),
            idleSamples: delta(idleSamples, earlier.idleSamples),
            framesEncoded: delta(framesEncoded, earlier.framesEncoded),
            encoderDropped: delta(encoderDropped, earlier.encoderDropped),
            framesSent: delta(framesSent, earlier.framesSent),
            sendDropped: delta(sendDropped, earlier.sendDropped),
            droppedAwaitingKeyframe: delta(droppedAwaitingKeyframe, earlier.droppedAwaitingKeyframe),
            keyframesSent: delta(keyframesSent, earlier.keyframesSent),
            bytesSent: delta(bytesSent, earlier.bytesSent)
        )
        let seconds = max(span, Self.shortestSpan).secondsValue
        let bitsPerKilobit = 1_000.0
        let kilobits = Double(counts.bytesSent) * 8 / bitsPerKilobit
        return Interval(counts: counts, kilobitsPerSecond: Int(kilobits / seconds), seconds: Int(seconds.rounded()))
    }
}

extension Duration {
    /// Whole and fractional seconds as one number.
    var secondsValue: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }

    /// Whole milliseconds, for events that report a duration.
    public var wholeMilliseconds: Int {
        Int(components.seconds) * 1_000 + Int(components.attoseconds / 1_000_000_000_000_000)
    }
}
