import CryptoKit
import Foundation
import Network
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
        guard isAuthorized, clientSupportsFrontmostApp else { return }
        send(MessageKind.frontmostApp, app)
    }

    /// Raw bytes, not JSON: a JPEG gains a third in base64 for nothing.
    func sendWallpaper(_ jpeg: Data) {
        guard isAuthorized, clientReadsWallpaper else { return }
        connection.send(Frame(kind: .wallpaper, payload: jpeg))
    }

    /// A client that did not ask for it fails on the unknown kind.
    func sendFileOffer(_ offer: FileOffer) {
        guard isAuthorized, clientAcceptsFileOffers else { return }
        send(MessageKind.fileOffer, offer)
    }

    /// A client that did not ask for it fails on the unknown kind.
    func sendHostSettings(_ settings: HostSettings) {
        guard isAuthorized, clientReadsHostSettings else { return }
        send(MessageKind.hostSettings, settings)
    }

    func sendFieldState(_ state: FieldState) {
        guard isAuthorized else { return }
        send(MessageKind.fieldState, state)
    }

    func sendPointer(_ point: NormalizedPoint) {
        guard isAuthorized else { return }
        send(MessageKind.pointerReport, point)
    }

    func send<T: Encodable>(_ kind: MessageKind, _ value: T) {
        guard let payload = try? MessageCodec.encode(value) else {
            fail(SessionError.malformedPayload(kind, SessionError.randomFailure))
            return
        }
        connection.send(Frame(kind: kind, payload: payload))
    }

    func fail(_ error: any Error) {
        guard state != .failed else { return }
        state = .failed
        // The Mac's window words it in the Mac's language; the peer is sent the English.
        let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        emit(.failed(because: error))

        // Cancel only once the transport took the explanation: cancelling right after `send` drops it
        // and the peer sees a bare disconnect.
        guard let payload = try? MessageCodec.encode(ErrorPayload(code: Self.errorCode(for: error), message: message)) else {
            connection.cancel()
            return
        }
        connection.send(FrameEncoder.encode(Frame(kind: .error, payload: payload))) { [connection] _ in
            connection.cancel()
        }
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
