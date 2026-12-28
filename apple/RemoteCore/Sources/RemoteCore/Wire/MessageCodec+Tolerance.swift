import Foundation

extension MessageCodec {
    /// Decodes a message a newer peer may have sent: nil, with `unknown` told why, when it is a case this build has no name for or carries a value it has none for where one is required. A payload that is simply malformed still throws.
    ///
    /// What a sender may assume: only a peer whose hello said `skipsUnknownMessages` reads this way on every path and keeps the session,
    /// so a new message goes unguarded to that peer alone, and keeps a capability guard when the sender depends on it having been carried out.
    public static func decodeIfKnown<Message: Decodable>(
        _ type: Message.Type, from data: Data, unknown: (UnknownWireValue) -> Void = { _ in }
    ) throws -> Message? {
        do {
            return try JSONDecoder().decode(KnownCase<Message>.self, from: data).value
        } catch let value as UnknownWireValue {
            unknown(value)
            return nil
        }
    }
}

/// Reads the case name before the synthesized decoding does: that refuses an unknown case with the same error as a payload naming no case at all, so the two could not be told apart afterwards.
struct KnownCase<Value: Decodable>: Decodable {
    let value: Value

    init(from decoder: any Decoder) throws {
        if let union = Value.self as? any WireUnion.Type,
           let names = try? decoder.container(keyedBy: WireCaseName.self).allKeys,
           names.count == 1, !union.hasWireCase(named: names[0].stringValue) {
            throw UnknownWireValue(type: Value.self, value: names[0].stringValue)
        }
        value = try Value(from: decoder)
    }
}

/// Nil in place of a value that held something this build has no name for.
struct KnownOrAbsent<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        do {
            value = try KnownCase<Value>(from: decoder).value
        } catch is UnknownWireValue {
            value = nil
        }
    }
}

private struct WireCaseName: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
