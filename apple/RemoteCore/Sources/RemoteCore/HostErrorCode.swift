/// Why the Mac ended or refused a session, as far as this app acts on it. The Mac sends `session` with every other failure, and a newer one may send more, so an unnamed code is kept as it came.
public enum HostErrorCode: RawRepresentable, Sendable, Equatable {
    /// The user pressed Stop on the Mac. A client must not reconnect: nothing is listening.
    case hostStopped
    /// Another phone is using this Mac. The newcomer is told so by code rather than by sentence, so it can offer to take over in its own language.
    case anotherDevice
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue {
        case "hostStopped": self = .hostStopped
        case "anotherDevice": self = .anotherDevice
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .hostStopped: "hostStopped"
        case .anotherDevice: "anotherDevice"
        case .unknown(let code): code
        }
    }

    public static func == (first: Self, second: Self) -> Bool { first.rawValue == second.rawValue }
}
