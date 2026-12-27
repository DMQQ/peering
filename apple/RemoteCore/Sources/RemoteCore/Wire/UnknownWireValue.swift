import Foundation

/// An enum case a newer peer sent that this build has no name for, met inside a message it otherwise reads.
/// Thrown out of decoding so the message can be skipped and the session kept: see ``MessageCodec/decodeIfKnown(_:from:unknown:)``.
public struct UnknownWireValue: Error, Hashable, Sendable {
    /// The enum, as this build names it.
    public let type: String
    /// The raw value or the case name the peer sent, cut short: it is a peer's text and it is logged.
    public let value: String

    init(type: Any.Type, value: String) {
        self.type = String(reflecting: type)
        self.value = String(value.prefix(64))
    }
}

/// A raw-value enum that crosses the wire inside a message. A value this build has no case for reads as ``unknownFallback`` when the enum has one and otherwise throws ``UnknownWireValue``, which costs an optional field its value, a list that element, and anything else the message.
public protocol WireEnum: RawRepresentable, Decodable where RawValue: Decodable {
    /// The case that already means "something else", for an enum that has one.
    static var unknownFallback: Self? { get }
}

extension WireEnum {
    public static var unknownFallback: Self? { nil }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(RawValue.self)
        guard let known = Self(rawValue: raw) ?? Self.unknownFallback else {
            throw UnknownWireValue(type: Self.self, value: "\(raw)")
        }
        self = known
    }
}

/// An enum whose cases carry their own fields, encoded as `{"caseName":{...}}`: the messages themselves and the choices nested in them.
public protocol WireUnion: Decodable {
    /// Whether this build has a case called `name`. Written in the enum's own file as `CodingKeys(stringValue: name) != nil`, since the synthesized keys are private to it.
    static func hasWireCase(named name: String) -> Bool
}

/// A part of a message that a list can lose one of and still mean what it meant: a source in the catalogue, a session in a snapshot.
protocol WireListElement: Decodable {}
