import Foundation

extension MacSession {
    /// What the session feels like: the straight path's round trip when the picture and pointer movement take it, else the control connection's.
    var perceivedLatencyMilliseconds: Double? {
        pathLatencyIsDirect ? pathLatencyMilliseconds ?? latencyMilliseconds : latencyMilliseconds
    }
}
