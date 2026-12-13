import Foundation

/// How large a control message, and the names a hello carries, may be. The Mac checks before decoding, so an oversized message is refused unread.
public enum ControlPayloadSize {
    /// The longest client ID or device name a hello may carry, in UTF-8 bytes.
    public static let identifierLimit = 256

    public static func fits(_ payload: Data, limit: Int = ProtocolInfo.maxControlPayload) -> Bool {
        payload.count <= limit
    }

    public static func fitsIdentifier(_ text: String) -> Bool {
        text.utf8.count <= identifierLimit
    }
}
