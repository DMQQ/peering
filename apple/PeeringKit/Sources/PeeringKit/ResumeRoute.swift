/// The path a dropped session redials, decided from what the phone can reach at that moment.
public enum ResumeRoute: Equatable, Sendable {
    /// Free and unmetered, so it leads even when the relay has time left.
    case tailnet(racingRelay: Bool)
    /// The LAN is out of reach: a LAN dial could only fail, and racing it costs the relay its head start.
    case relay
    case discoveredLAN
    /// Bonjour not listing the Mac is the expected state of a resume (the Mac withdraws while a phone is connected), so the last good address is dialled first.
    case rememberedLAN(racingRelay: Bool)
    /// Paired and not here yet: wait for the next rung rather than end a resume that has not failed.
    case wait

    public struct Reach: Equatable, Sendable {
        public var lanReachable: Bool
        /// Relay switched on and this Mac pinned to it.
        public var relayAllowed: Bool
        public var hasTailnetAddress: Bool
        public var macVisibleOnLAN: Bool
        public var hasRememberedLANAddress: Bool

        public init(lanReachable: Bool, relayAllowed: Bool, hasTailnetAddress: Bool, macVisibleOnLAN: Bool, hasRememberedLANAddress: Bool) {
            self.lanReachable = lanReachable
            self.relayAllowed = relayAllowed
            self.hasTailnetAddress = hasTailnetAddress
            self.macVisibleOnLAN = macVisibleOnLAN
            self.hasRememberedLANAddress = hasRememberedLANAddress
        }
    }

    public static func choose(_ reach: Reach) -> ResumeRoute {
        if !reach.lanReachable, reach.hasTailnetAddress { return .tailnet(racingRelay: reach.relayAllowed) }
        if !reach.lanReachable, reach.relayAllowed { return .relay }
        if reach.macVisibleOnLAN { return .discoveredLAN }
        if reach.hasRememberedLANAddress { return .rememberedLAN(racingRelay: reach.relayAllowed) }
        // Wi-Fi is not the Mac's LAN: on someone else's network a Mac known only by its tailnet address otherwise waited forever.
        if reach.hasTailnetAddress { return .tailnet(racingRelay: reach.relayAllowed) }
        if reach.relayAllowed { return .relay }
        return .wait
    }

    /// Whether a phone coming to the front should cut a rung's wait short. A remembered address counts: Bonjour results are stale at that moment. Where nothing is dialable, cutting the wait would spend the rung rather than skip it.
    public static func canDialWithoutWaiting(_ reach: Reach) -> Bool {
        reach.macVisibleOnLAN || reach.hasRememberedLANAddress || reach.relayAllowed || reach.hasTailnetAddress
    }
}
