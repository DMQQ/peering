import Citadel
import Foundation
import NIOCore
import NIOPosix

/// Why a connection gave no shell, in terms the user can act on. Worked out here because only this package sees NIO's and Citadel's error types; past it they are a string.
public enum SSHFailureKind: Sendable, Equatable {
    case nameNotFound
    case refused
    case unreachable
    case timedOut
    case signInRejected
    case hostKeyChanged
    case hostKeyRejected
    case other

    public static func of(_ error: any Error) -> SSHFailureKind {
        if let error = error as? SSHSessionError { return error.failureKind }
        if let error = error as? NIOConnectionError {
            return of(dnsFailed: error.dnsAError != nil || error.dnsAAAAError != nil, attempts: error.connectionErrors.map(\.error))
        }
        if let error = error as? IOError { return of(errno: error.errnoCode) }
        if let error = error as? ChannelError, case .connectTimeout = error { return .timedOut }
        if let error = error as? SSHClientError {
            switch error {
            case .allAuthenticationOptionsFailed, .unsupportedPasswordAuthentication, .unsupportedPrivateKeyAuthentication:
                return .signInRejected
            default:
                return .other
            }
        }
        return .other
    }

    /// Split out because `NIOConnectionError` cannot be built outside NIO. An attempt that reached an address says more than the lookup: one of A and AAAA failing is normal.
    static func of(dnsFailed: Bool, attempts: [any Error]) -> SSHFailureKind {
        if let known = attempts.lazy.map({ of($0) }).first(where: { $0 != .other }) { return known }
        return attempts.isEmpty && dnsFailed ? .nameNotFound : .other
    }

    static func of(errno: CInt) -> SSHFailureKind {
        switch errno {
        case ECONNREFUSED: return .refused
        case ETIMEDOUT: return .timedOut
        case ENETDOWN, ENETUNREACH, EHOSTUNREACH, EHOSTDOWN: return .unreachable
        default: return .other
        }
    }

    /// What a shell that ended this way offers, the first being the one to lead with. A changed key offers no plain retry, which would only fail the same way.
    public func recoveries(signsInWithKey: Bool) -> [SSHRecovery] {
        switch self {
        case .hostKeyChanged: return [.forgetKey, .edit]
        case .nameNotFound: return [.edit, .retry]
        case .signInRejected: return signsInWithKey ? [.retry, .edit] : [.askPassword, .edit]
        case .refused, .unreachable, .timedOut, .hostKeyRejected, .other: return [.retry, .edit]
        }
    }
}

public enum SSHRecovery: Sendable, Equatable {
    case retry
    /// Dial again after asking for the password, since the stored one was just turned down.
    case askPassword
    /// Forget the pinned key so the next dial asks about the new one at first sight.
    case forgetKey
    case edit
}

extension SSHSessionError {
    public var failureKind: SSHFailureKind {
        switch self {
        case .hostKeyChanged: return .hostKeyChanged
        case .hostKeyRejected: return .hostKeyRejected
        case .connectFailed(let kind, _): return kind
        case .transport, .notConnected, .browse, .forward, .hostKeysUnreadable: return .other
        }
    }
}
