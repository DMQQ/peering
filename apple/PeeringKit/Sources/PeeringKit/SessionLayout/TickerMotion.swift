import Foundation

/// How far a line too wide for its slot has slid: it rests at its start, crosses once, and rests again. A copy follows one gap behind, so the end of a crossing looks exactly like the rest it returns to.
public struct TickerMotion: Sendable, Equatable {
    public var pointsPerSecond: Double
    public var gap: Double
    /// The pause is what keeps this a detail: a line that restarts the moment it arrives is a loop the eye starts waiting for.
    public var rest: TimeInterval
    /// How much narrower than its slot a sliding line must get before it stops. Without it a line whose figures change width around the limit started and stopped twice a second.
    public var slack: Double

    public init(pointsPerSecond: Double = 22, gap: Double = 28, rest: TimeInterval = 2.5, slack: Double = 12) {
        self.pointsPerSecond = pointsPerSecond
        self.gap = gap
        self.rest = rest
        self.slack = slack
    }

    public func slides(contentWidth: Double, availableWidth: Double, wasSliding: Bool) -> Bool {
        guard availableWidth > 0 else { return false }
        return contentWidth > availableWidth + (wasSliding ? -slack : 0.5)
    }

    /// Counted from the start of this crossing alone. Trap: taken from one running clock and wrapped by the crossing's length, the offset jumped whenever a figure changed the line's width, because the length it was wrapped by changed with it.
    public func offset(sinceCrossingBegan elapsed: TimeInterval) -> Double {
        max(0, elapsed - rest) * pointsPerSecond
    }

    /// The copy has reached the start: the next crossing begins from rest.
    public func crossingIsDone(sinceCrossingBegan elapsed: TimeInterval, contentWidth: Double) -> Bool {
        offset(sinceCrossingBegan: elapsed) >= contentWidth + gap
    }

    /// How solid the leading edge is drawn, 0 to 1: whole while a line rests or arrives there, faded while one leaves through it.
    public func leadingEdgeOpacity(offset: Double, contentWidth: Double, fadeWidth: Double) -> Double {
        guard fadeWidth > 0 else { return 1 }
        let leaving = 1 - offset / fadeWidth
        let arriving = 1 - (contentWidth + gap - offset) / fadeWidth
        return min(1, max(0, max(leaving, arriving)))
    }
}
