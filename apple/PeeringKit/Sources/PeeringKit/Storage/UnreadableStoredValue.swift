import Foundation

/// What a log line may say about a stored value this build could not read. Never the content: it is the person's.
public struct UnreadableStoredValue: Equatable, Sendable {
    public enum Reason: String, Sendable {
        /// Something other than bytes sits under the key.
        case notData
        /// Something other than text sits under a key kept as text.
        case notText
        case dataCorrupted
        case typeMismatch
        case keyNotFound
        case valueNotFound
        case other
    }

    public let key: String
    public let byteCount: Int
    public let reason: Reason

    public init(key: String, byteCount: Int, reason: Reason) {
        self.key = key
        self.byteCount = byteCount
        self.reason = reason
    }
}

extension UnreadableStoredValue.Reason {
    /// Only the kind of failure: a decoding error's own description names coding paths, and a dictionary's keys are content.
    init(_ error: any Error) {
        switch error {
        case DecodingError.dataCorrupted: self = .dataCorrupted
        case DecodingError.typeMismatch: self = .typeMismatch
        case DecodingError.keyNotFound: self = .keyNotFound
        case DecodingError.valueNotFound: self = .valueNotFound
        default: self = .other
        }
    }
}
