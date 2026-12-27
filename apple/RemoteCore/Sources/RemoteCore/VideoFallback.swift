import Foundation

public enum VideoTransport: String, Codable, Sendable, Equatable, CaseIterable, WireEnum {
    case primary
    /// Video here shares the link that carries input and the catalogue, which is worth the price
    /// only when the alternative is no picture at all, which is why the rate is capped. See
    case control
}

/// The client decides, because the host cannot see whether its datagrams arrive: nothing
/// acknowledges them, and a send into a network that drops it looks like a send that worked.
public struct VideoTransportRequest: Codable, Sendable, Equatable {
    public let transport: VideoTransport
    public let reason: String

    public init(transport: VideoTransport, reason: String) {
        self.transport = transport
        self.reason = reason
    }
}

/// Figures for a picture moved onto the control channel at a phone's request (``VideoTransportRequest``), which the Mac serves, and the window the picture watchdog judges a control channel by.
public enum VideoFallbackPolicy {
    /// The client pings once a second, so a pong inside five seconds is four missed round trips.
    public static let controlHealthWindow: TimeInterval = 5

    /// The `low` tier: the host applies it as a ceiling while the picture shares the channel that carries input.
    public static let controlChannelBitrateKbps = VideoQualityTier.low.rawValue

    /// The client sends its tier the moment a session is ready, so reaching this means the command
    /// was lost rather than that nobody spoke.
    public static let preferredTransportBitrateKbps = VideoQualityTier.high.rawValue
}
