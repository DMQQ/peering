import RemoteCore

/// Remembers the last secret the Mac sent, in memory only.
///
/// A secret pushed from the phone to a Mac arrives on its pasteboard without the mark, and would be shown and kept when it is next pulled.
public struct ConcealedClipboard: Sendable {
    private var secret: String?

    public init() {}

    /// The payload as the phone is to treat it.
    public mutating func received(_ payload: ClipboardPayload) -> ClipboardPayload {
        if payload.isConcealed {
            secret = payload.text
            return payload
        }
        guard let text = payload.text, holds(text) else { return payload }
        return payload.markedConcealed()
    }

    public func holds(_ text: String) -> Bool {
        !text.isEmpty && text == secret
    }
}
