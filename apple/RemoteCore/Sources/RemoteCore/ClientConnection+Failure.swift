import Foundation

extension ClientConnection {
    public enum Failure: LocalizedError, Sendable, Equatable {
        case timedOut(TimeInterval)
        case cancelled
        case hostClosed
        case refused(String)
        case transport(String)
        case network(NetworkFailureText.Kind)
        /// The byte stream could not be framed.
        case malformed(String)
        /// The Mac's TLS found no protocol in common with this app's: the two run different protocol versions, and neither learns the other's number.
        case versionMismatch

        public var errorDescription: String? {
            switch self {
            case .timedOut(let seconds):
                return "Timed out after \(Int(seconds))s waiting for the Mac to answer."
            case .cancelled:
                return "Connection cancelled."
            case .hostClosed:
                return "The Mac closed the connection."
            case .refused(let message):
                return "The Mac refused the session: \(message)"
            case .transport(let message), .malformed(let message):
                return message
            case .network(let kind):
                return NetworkFailureText.sentence(for: kind)
            case .versionMismatch:
                return "The Mac and this app are running different versions of Peering. Update whichever is older."
            }
        }

        /// Why a QUIC connection ended, as the failure it is. Every ending used to be reported as the Mac closing it, an idle timeout and another protocol version included.
        init(_ ending: QuicConnection.Ending) {
            switch ending {
            case .idleTimeout:
                self = .network(.connectionLost)
            case .peer(isApplication: true, _, _), .unrecorded:
                self = .hostClosed
            case .peer(isApplication: false, _, _):
                self = ending.isProtocolRefusal ? .versionMismatch : .network(.failed)
            case .local(isApplication: true, _, QuicFrameLink.unreadableStream), .local(isApplication: true, _, QuicFrameLink.tooMuchBeforeHello):
                self = .malformed("The Mac sent something this app could not read.")
            case .local(isApplication: true, _, let reason):
                // Not `cancelled`: a close the owner asked for finishes the connection itself before the link reports it, so this one was the link's own doing.
                self = .transport("The connection was closed from this end (\(reason)).")
            case .local(isApplication: false, _, _):
                self = .network(.failed)
            }
        }
    }
}
