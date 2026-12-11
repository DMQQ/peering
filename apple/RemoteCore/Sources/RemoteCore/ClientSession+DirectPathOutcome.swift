extension ClientSession.DirectPath {
    /// How long the attempt is given before it is called failed. A punch that works opens within a couple of seconds.
    public static let verdictAfter: Double = 8

    /// What an attempt still in progress comes to when its time is up: a failure with a reason, instead of "nothing back yet" for the rest of the session. Anything already decided stays.
    public func verdict() -> Self {
        switch self {
        case .noAddress: .gaveUp(.relayHasNoAddress)
        case .probing(let peer): .gaveUp(.noAnswer(peer: peer))
        case .notTried, .addressUnusable, .open, .gaveUp: self
        }
    }

    /// Whether the attempt has an outcome worth recording: it worked, or it failed for a reason.
    public var isResolved: Bool {
        switch self {
        case .open, .gaveUp, .addressUnusable: true
        case .notTried, .noAddress, .probing: false
        }
    }

    /// A stable name for analytics, with no addresses in it.
    public var outcomeName: String {
        switch self {
        case .notTried: "not_tried"
        case .noAddress: "no_address"
        case .probing: "probing"
        case .addressUnusable: "address_unusable"
        case .open: "open"
        case .gaveUp(.relayHasNoAddress): "relay_has_no_address"
        case .gaveUp(.noAnswer): "no_answer"
        }
    }

    /// `ipv4`, `ipv6` or `tailnet` for the address the attempt knocked on, or `nil` when it had none. The address itself never leaves the device.
    public var peerFamily: String? {
        let peer: String
        switch self {
        case .probing(let address), .addressUnusable(let address), .open(let address), .gaveUp(.noAnswer(let address)): peer = address
        case .notTried, .noAddress, .gaveUp(.relayHasNoAddress): return nil
        }
        guard let colon = peer.lastIndex(of: ":") else { return nil }
        let host = peer[..<colon]
        if AddressScope.isInTailnetRange(String(host)) { return "tailnet" }
        // A v4-mapped address (`::ffff:a.b.c.d`) is written in v6 form but reaches an IPv4 host.
        return host.contains(".") || !host.contains(":") ? "ipv4" : "ipv6"
    }

    /// Whether the attempt has run long enough to be called.
    public static func verdictIsDue(after elapsed: Duration) -> Bool {
        elapsed >= .seconds(verdictAfter)
    }

    /// The state after `outcome` is reported, or `nil` when it is not news. A path that is open or given up on is not taken back by a later look-up saying "knocking": the probe loop re-asks the relay periodically and would otherwise put it back.
    public func updated(with outcome: Self) -> Self? {
        switch (self, outcome) {
        case (.open, .probing), (.gaveUp, .probing): nil
        default: self == outcome ? nil : outcome
        }
    }
}
