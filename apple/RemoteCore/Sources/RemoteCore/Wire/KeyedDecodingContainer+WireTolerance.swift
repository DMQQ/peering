import Foundation

/// What decoding inside this module resolves to for the wire's enums and lists, synthesized or written by hand, so every message follows one set of rules without an `init(from:)` of its own.
/// Only inside RemoteCore: a type in another module that holds one of these decodes it strictly.
extension KeyedDecodingContainer {
    func decode<Union: WireUnion>(_ type: Union.Type, forKey key: Key) throws -> Union {
        try decode(KnownCase<Union>.self, forKey: key).value
    }

    func decodeIfPresent<Union: WireUnion>(_ type: Union.Type, forKey key: Key) throws -> Union? {
        try decodeIfPresent(KnownOrAbsent<Union>.self, forKey: key)?.value
    }

    func decodeIfPresent<Value: WireEnum>(_ type: Value.Type, forKey key: Key) throws -> Value? {
        try decodeIfPresent(KnownOrAbsent<Value>.self, forKey: key)?.value
    }

    func decode<Value: WireEnum>(_ type: [Value].Type, forKey key: Key) throws -> [Value] {
        try decode(KnownElements<Value>.self, forKey: key).elements
    }

    func decodeIfPresent<Value: WireEnum>(_ type: [Value].Type, forKey key: Key) throws -> [Value]? {
        try decodeIfPresent(KnownElements<Value>.self, forKey: key)?.elements
    }

    func decode<Element: WireListElement>(_ type: [Element].Type, forKey key: Key) throws -> [Element] {
        try decode(KnownElements<Element>.self, forKey: key).elements
    }

    func decodeIfPresent<Element: WireListElement>(_ type: [Element].Type, forKey key: Key) throws -> [Element]? {
        try decodeIfPresent(KnownElements<Element>.self, forKey: key)?.elements
    }
}

/// A list without the elements that held something this build has no name for. A malformed element still fails the list.
private struct KnownElements<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: any Decoder) throws {
        var list = try decoder.unkeyedContainer()
        var known: [Element] = []
        // Each element is read through a wrapper that cannot throw for an unknown value: an unkeyed container does not move past an element whose decoding threw.
        while !list.isAtEnd {
            if let element = try list.decode(KnownOrAbsent<Element>.self).value { known.append(element) }
        }
        elements = known
    }
}
