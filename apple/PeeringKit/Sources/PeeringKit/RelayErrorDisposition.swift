import RemoteCore

/// What an `error` from the relay means for a Mac's registration socket.
public enum RelayErrorDisposition: Sendable, Equatable {
    case registrationRefused
    case requestRefused

    /// Before `registered` every error refuses the registration. After it the relay uses `error` for one request it
    /// would not take (relay/src/signalling: `invalid`, `protocol`, `tooManyRequests`); only `unauthorized` says this
    /// socket no longer counts as a registered host.
    public static func decide(code: RelayErrorCode, registered: Bool) -> RelayErrorDisposition {
        guard registered else { return .registrationRefused }
        return code == .unauthorized ? .registrationRefused : .requestRefused
    }
}
