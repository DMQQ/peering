/// Why the relay refused something, as far as this app acts on it. A newer relay may send a code this build has no name for, so an unnamed one is kept as it came rather than failing the message.
public enum RelayErrorCode: RawRepresentable, Sendable, Equatable {
    case quotaExceeded
    /// The ordinary first answer to a peer request, not a failure.
    case peerAddressUnknown
    case versionMismatch
    case unauthorized
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue {
        case "quotaExceeded": self = .quotaExceeded
        case "peerAddressUnknown": self = .peerAddressUnknown
        case "version": self = .versionMismatch
        case "unauthorized": self = .unauthorized
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .quotaExceeded: "quotaExceeded"
        case .peerAddressUnknown: "peerAddressUnknown"
        case .versionMismatch: "version"
        case .unauthorized: "unauthorized"
        case .unknown(let code): code
        }
    }

    public static func == (first: Self, second: Self) -> Bool { first.rawValue == second.rawValue }
}
