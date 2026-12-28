/// What the "Wake Mac on LAN" menu item is: offered, or switched off with the reason said under its name.
public enum WakeOffer: Equatable, Sendable {
    case offered
    /// The Mac gives its hardware address when it first connects, so until then there is nothing to send a wake packet to.
    case noAddressYet
    case alreadyAwake

    public init(hasAddress: Bool, isReachable: Bool) {
        if !hasAddress {
            self = .noAddressYet
        } else {
            self = isReachable ? .alreadyAwake : .offered
        }
    }
}
