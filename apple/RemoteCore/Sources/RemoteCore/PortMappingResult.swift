import Foundation

/// What the router answered when the Mac asked it to forward its UDP port, in the names analytics uses. A public side in carrier-grade or private space means another NAT sits in front of the router, and no forwarding on the router gets past it.
public enum PortMappingResult: String, Sendable, CaseIterable {
    case notAsked = "not_asked"
    case refused
    case publicAddress = "public"
    case carrierGradeNAT = "cgnat"
    case doubleNAT = "double_nat"

    /// `externalAddress` and `externalPort` are in network byte order, as the system hands them over.
    public init(errorCode: Int32, externalAddress: UInt32, externalPort: UInt16) {
        guard errorCode == 0, externalPort != 0, let host = DirectCandidates.ipv4Text(networkOrder: externalAddress) else {
            self = .refused
            return
        }
        self.init(publicSide: host)
    }

    init(publicSide host: String) {
        if DirectCandidates.isPubliclyRoutable(ipv4: host) {
            self = .publicAddress
        } else if DirectCandidates.isCarrierGradeNAT(ipv4: host) {
            self = .carrierGradeNAT
        } else {
            self = .doubleNAT
        }
    }
}
