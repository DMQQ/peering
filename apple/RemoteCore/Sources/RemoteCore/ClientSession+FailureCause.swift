import Foundation

extension ClientSession {
    // The name the cause had while it was nested here, for the call sites not yet moved to the top-level one.
    public typealias FailureCause = RemoteCore.FailureCause
}

extension ClientConnection.Failure {
    /// A transport failure like any other in the log and in analytics, named so the app can word this one.
    static let lanAddressNotFound = ClientConnection.Failure.transport("The Mac's address on this network could not be found.")
}

extension ClientSession.FailureReason {
    init(_ failure: ClientConnection.Failure) {
        switch failure {
        case .timedOut: self = .timedOut
        case .hostClosed: self = .hostClosed
        case .refused: self = .refused
        case .versionMismatch: self = .protocolMismatch
        case .cancelled, .transport, .network, .malformed: self = .transport
        }
    }
}

extension ClientSession.Failure {
    var cause: FailureCause? {
        switch self {
        case .busy: return .sessionBusy
        case .anotherDeviceConnected: return .anotherDeviceConnected
        case .handshakeTimedOut: return .handshakeTimedOut
        case .pinsUnreadable: return .pinsUnreadable
        case .commitmentMismatch, .noServerKey, .unexpected: return .handshakeUnreadable
        case .protocolMismatch(let client, let host): return .protocolMismatch(client: client, host: host)
        case .pinMismatch(let hostID): return .identityChanged(hostID: hostID)
        case .noPinOnFile(let hostID): return .noPinOnFile(hostID: hostID)
        case .hostIDMismatch(let dialled, let answered): return .hostIDMismatch(dialled: dialled, answered: answered)
        case .identity: return nil
        }
    }
}

extension RelaySignallingError {
    var cause: FailureCause? {
        switch self {
        case .timedOut: return .relayTimedOut
        case .hostOffline: return .relayHostOffline
        case .nonWebSocketResponse, .unexpectedResponse: return .relayUnavailable
        case .refused(let code, let message):
            guard code == .versionMismatch else { return .relayRefused(message: message) }
            let versions = Self.versions(inRefusal: message)
            return .relayVersionMismatch(host: versions.host, client: versions.client)
        }
    }

    /// The two numbers in the relay's "host speaks v1, client speaks v2".
    static func versions(inRefusal message: String) -> (host: Int?, client: Int?) {
        (version(in: message, after: "host speaks v"), version(in: message, after: "client speaks v"))
    }

    private static func version(in message: String, after marker: String) -> Int? {
        guard let range = message.range(of: marker) else { return nil }
        return Int(message[range.upperBound...].prefix(while: { $0.isASCII && $0.isNumber }))
    }
}
