import Foundation
import PeeringKit

extension MacSession {
    /// What the session feels like: the straight path's round trip when the picture and pointer movement take it, else the control connection's.
    var perceivedLatencyMilliseconds: Double? {
        pathLatencyIsDirect ? pathLatencyMilliseconds ?? latencyMilliseconds : latencyMilliseconds
    }

    /// Written only when it flips: the pill's dot reads this, and reading the raw figure redrew the whole session screen on every ping.
    func updateLatencyIsPoor() {
        let isPoor = perceivedLatencyMilliseconds.map { LatencyQuality.of(milliseconds: $0) == .poor } ?? false
        if latencyIsPoor != isPoor { latencyIsPoor = isPoor }
    }
}
