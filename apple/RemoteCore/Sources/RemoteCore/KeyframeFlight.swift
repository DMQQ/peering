import Foundation

/// One keyframe on the wire at a time. A new connection takes several round trips to carry one, the frames behind it are dropped meanwhile, and each drop used to ask for another: ten keyframes in a second and a half, every one waiting behind the first.
public struct KeyframeFlight: Sendable {
    public private(set) var inFlight = false
    private var owed = false

    public init() {}

    public mutating func sendStarted(isKeyframe: Bool) {
        if isKeyframe { inFlight = true }
    }

    /// Whether to ask the encoder now. While a keyframe is still going out the ask is remembered and made once it has left.
    public mutating func shouldAsk() -> Bool {
        guard inFlight else { return true }
        owed = true
        return false
    }

    /// Whether an ask held back while it was going out is due now.
    public mutating func sendFinished(isKeyframe: Bool) -> Bool {
        guard isKeyframe, inFlight else { return false }
        inFlight = false
        defer { owed = false }
        return owed
    }

    public mutating func reset() {
        inFlight = false
        owed = false
    }
}
