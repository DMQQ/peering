import CryptoKit
import Foundation
import Network
import PeeringKit
import RemoteCore
import Security
import os

extension HostSession {
    /// Refuses a message larger than `limit` before it is parsed.
    func requireFits(_ frame: Frame, as kind: MessageKind, limit: Int = HostSession.maxControlPayload) throws {
        guard ControlPayloadSize.fits(frame.payload, limit: limit) else {
            throw SessionError.oversizedPayload(kind, bytes: frame.payload.count)
        }
    }

    /// A control message: refused unread when oversized, then decoded.
    func decodeControl<T: Decodable>(_ type: T.Type, from frame: Frame, as kind: MessageKind, limit: Int = HostSession.maxControlPayload) throws -> T {
        try requireFits(frame, as: kind, limit: limit)
        return try decode(type, from: frame, as: kind)
    }

    func decode<T: Decodable>(_ type: T.Type, from frame: Frame, as kind: MessageKind) throws -> T {
        do {
            return try MessageCodec.decode(type, from: frame.payload)
        } catch {
            throw SessionError.malformedPayload(kind, error)
        }
    }

    /// A request a newer phone may have sent, refused unread when oversized: nil when it is a case, or carries a value, this build has no name for. See ``read(_:from:as:)``.
    func readControl<T: Decodable>(_ type: T.Type, from frame: Frame, as kind: MessageKind, limit: Int = HostSession.maxControlPayload) throws -> T? {
        try requireFits(frame, as: kind, limit: limit)
        return try read(type, from: frame, as: kind)
    }

    /// Decodes a request once. One this build has no name for is skipped with a line, once for the session; a malformed one still throws and ends it.
    func read<T: Decodable>(_ type: T.Type, from frame: Frame, as kind: MessageKind) throws -> T? {
        var skipped: [WireSkip] = []
        do {
            let message = try MessageCodec.decodeIfKnown(type, from: frame.payload) { skipped.append(.value($0, in: kind)) }
            WireSkipLog.write(skipLog.firstSightings(in: skipped))
            return message
        } catch {
            throw SessionError.malformedPayload(kind, error)
        }
    }

    /// Tells the client what stands between it and the picture, or clears it. Never fails the session.
    func sendNotice(_ payload: NoticePayload) {
        guard isAuthorized else { return }
        send(MessageKind.notice, payload)
    }

    func sendTextFocus(_ focus: TextFocus) {
        guard isAuthorized else { return }
        send(MessageKind.textFocus, focus)
    }

    /// A client that did not ask for it fails on the unknown kind.
    func sendFrontmostApp(_ app: FrontmostApp) {
        guard isAuthorized, capabilities.supportsFrontmostApp else { return }
        send(MessageKind.frontmostApp, app)
    }

    /// For a send entered from another thread (the main actor, a pty reader, an agent's queue): the session's state lives on the connection's queue. Always a hop, never inline, so calls from one thread go out in the order they were made.
    func onConnectionQueue(_ work: @escaping @Sendable (HostSession) -> Void) {
        connection.onQueue { [weak self] in
            if let self { work(self) }
        }
    }

    /// Raw bytes, not JSON: a JPEG gains a third in base64 for nothing. Called on the main thread.
    func sendWallpaper(_ jpeg: Data) {
        onConnectionQueue { session in
            guard session.isAuthorized, session.capabilities.readsWallpaper else { return }
            session.connection.send(Frame(kind: .wallpaper, payload: jpeg))
        }
    }

    /// A client that did not ask for it fails on the unknown kind.
    func sendFileOffer(_ offer: FileOffer) {
        guard isAuthorized, capabilities.acceptsFileOffers else { return }
        send(MessageKind.fileOffer, offer)
    }

    /// A client that did not ask for it fails on the unknown kind. Called on the main actor.
    func sendHostSettings(_ settings: HostSettings) {
        onConnectionQueue { session in
            guard session.isAuthorized, session.capabilities.readsHostSettings else { return }
            session.send(MessageKind.hostSettings, settings)
        }
    }

    func sendFieldState(_ state: FieldState) {
        guard isAuthorized else { return }
        send(MessageKind.fieldState, state)
    }

    func sendPointer(_ point: NormalizedPoint) {
        guard isAuthorized else { return }
        send(MessageKind.pointerReport, point)
    }

    /// Connection queue only: it can end in ``fail(_:)``.
    func send<T: Encodable>(_ kind: MessageKind, _ value: T) {
        guard let payload = try? MessageCodec.encode(value) else {
            fail(SessionError.malformedPayload(kind, SessionError.randomFailure))
            return
        }
        connection.send(Frame(kind: kind, payload: payload))
    }

    /// Connection queue only. The last thing the peer hears from this session.
    func sendThenClose<T: Encodable>(_ kind: MessageKind, _ value: T) {
        guard let payload = try? MessageCodec.encode(value) else { return connection.cancel() }
        connection.sendThenClose(Frame(kind: kind, payload: payload))
    }

    /// Connection queue only.
    func fail(_ error: any Error) {
        guard state != .failed else { return }
        state = .failed
        // The Mac's window words it in the Mac's language; the peer is sent the English.
        let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        emit(.failed(because: error))
        sendThenClose(.error, ErrorPayload(code: Self.errorCode(for: error), message: message))
    }

    private static func errorCode(for error: any Error) -> String {
        if case SessionError.anotherDeviceConnected = error { return ErrorPayload.anotherDeviceCode }
        return "session"
    }

    static func randomBytes(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else {
            throw SessionError.randomFailure
        }
        return Data(bytes)
    }
}
