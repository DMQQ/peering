import Foundation

extension ClientConnection {
    // MARK: - Send

    /// The largest payload the Mac reads in a frame of `kind`.
    static func payloadLimit(for kind: MessageKind) -> Int {
        kind == .previewRequest ? PreviewProxyLimits.maxRequestFrameBytes : ProtocolInfo.maxControlPayload
    }

    /// Why `frame` must not be sent, if it must not. A payload over the Mac's limit for its kind is dropped here: the Mac treats it as malformed and ends the session, and the resume then replays it.
    private func refusal(of frame: Frame) -> FramingError? {
        guard frame.payload.count > Self.payloadLimit(for: frame.kind) else { return nil }
        transportLog.error("dropped a \(String(describing: frame.kind), privacy: .public) frame of \(frame.payload.count) bytes, over the control limit")
        return .frameTooLarge(declared: UInt32(frame.payload.count + 1))
    }

    public func send(_ frame: Frame) {
        guard refusal(of: frame) == nil else { return }
        if let router, router(frame, nil) { return }
        quic?.send(frame)
    }

    /// Reports once the network stack has taken the frame, or why it could not: the signal a long transfer paces itself on.
    public func send<T: Encodable>(
        _ kind: MessageKind,
        _ value: T,
        completion: @escaping @Sendable (Error?) -> Void
    ) {
        do {
            send(Frame(kind: kind, payload: try MessageCodec.encode(value)), completion: completion)
        } catch {
            completion(error)
        }
    }

    /// Reports once the network stack has taken the frame, or why it could not.
    public func send(_ frame: Frame, completion: @escaping @Sendable (Error?) -> Void) {
        if let refusal = refusal(of: frame) { return completion(refusal) }
        if let router, router(frame, completion) { return }
        guard let quic else { return completion(Failure.cancelled) }
        quic.send(frame, completion: completion)
    }

/// Encodes and sends a command. An encode failure is a programming error, so it is logged, not thrown.
    public func send(_ command: RemoteCommand) {
        do {
            send(Frame(kind: .command, payload: try MessageCodec.encode(command)))
        } catch {
            transportLog.error("could not encode \(String(describing: command), privacy: .public): \(error)")
        }
    }

    public func send<T: Encodable>(_ kind: MessageKind, _ value: T) {
        do {
            send(Frame(kind: kind, payload: try MessageCodec.encode(value)))
        } catch {
            transportLog.error("could not encode a \(String(describing: kind), privacy: .public) payload")
        }
    }
}
