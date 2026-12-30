/// The first-run tour's pages: its steps, then the paywall for someone who owes it.
public struct TourPages: Equatable, Sendable {
    public let count: Int
    public let endsOnPaywall: Bool

    /// Trap: buying is what stops the paywall being owed, so without `reachedPaywall` the page vanished under the person who had just paid, taking the thank-you and the way out with it.
    public init(steps: Int, owesPaywall: Bool, reachedPaywall: Bool, hasBought: Bool) {
        endsOnPaywall = owesPaywall || (reachedPaywall && hasBought)
        count = steps + (endsOnPaywall ? 1 : 0)
    }

    public func isPaywall(_ index: Int) -> Bool { endsOnPaywall && index == count - 1 }

    public func isLast(_ index: Int) -> Bool { index >= count - 1 }
}
