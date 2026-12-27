import Foundation

/// A JSON value as the bytes it occupies in a document, so an edit can replace one value and leave every other byte alone.
struct JSONTextNode {
    enum Content {
        case object([Member])
        case array([JSONTextNode])
        case string
        case scalar
    }

    struct Member {
        /// The quoted key, as written.
        let key: Range<Int>
        let value: JSONTextNode

        var range: Range<Int> { key.lowerBound..<value.range.upperBound }
    }

    let range: Range<Int>
    let content: Content

    var members: [Member]? {
        if case .object(let members) = content { return members }
        return nil
    }

    var elements: [JSONTextNode]? {
        if case .array(let elements) = content { return elements }
        return nil
    }

    /// The bytes of each child of an object or an array, a member's key included.
    var children: [Range<Int>] {
        switch content {
        case .object(let members): members.map(\.range)
        case .array(let elements): elements.map(\.range)
        case .string, .scalar: []
        }
    }
}

/// Reads a document that a JSON parser has already accepted, only to learn where each value starts and ends.
struct JSONTextScanner {
    private let bytes: [UInt8]
    private var index = 0

    /// Nil when the bytes are not one JSON value, which a caller that validated first never sees.
    static func document(_ bytes: [UInt8]) -> JSONTextNode? {
        var scanner = JSONTextScanner(bytes: bytes)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { scanner.index = 3 }
        scanner.skipWhitespace()
        guard let root = scanner.value() else { return nil }
        scanner.skipWhitespace()
        return scanner.index == bytes.count ? root : nil
    }

    /// A string as it reads once its escapes are resolved.
    static func text(of range: Range<Int>, in bytes: [UInt8]) -> String? {
        try? JSONSerialization.jsonObject(with: Data(bytes[range]), options: .fragmentsAllowed) as? String
    }

    private init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    private var current: UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func skipWhitespace() {
        while let byte = current, byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D { index += 1 }
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        guard current == byte else { return false }
        index += 1
        return true
    }

    private mutating func value() -> JSONTextNode? {
        let start = index
        switch current {
        case UInt8(ascii: "{"):
            guard let members = list(closedBy: UInt8(ascii: "}"), item: { $0.member() }) else { return nil }
            return JSONTextNode(range: start..<index, content: .object(members))
        case UInt8(ascii: "["):
            guard let elements = list(closedBy: UInt8(ascii: "]"), item: { $0.value() }) else { return nil }
            return JSONTextNode(range: start..<index, content: .array(elements))
        case UInt8(ascii: "\""):
            return string().map { JSONTextNode(range: $0, content: .string) }
        default:
            while let byte = current, !Self.endsScalar(byte) { index += 1 }
            return index > start ? JSONTextNode(range: start..<index, content: .scalar) : nil
        }
    }

    private static func endsScalar(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: ",") || byte == UInt8(ascii: "]") || byte == UInt8(ascii: "}")
            || byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    private mutating func list<Item>(closedBy close: UInt8, item: (inout JSONTextScanner) -> Item?) -> [Item]? {
        index += 1
        var items: [Item] = []
        skipWhitespace()
        if take(close) { return items }
        while true {
            skipWhitespace()
            guard let next = item(&self) else { return nil }
            items.append(next)
            skipWhitespace()
            if take(close) { return items }
            guard take(UInt8(ascii: ",")) else { return nil }
        }
    }

    private mutating func member() -> JSONTextNode.Member? {
        guard let key = string() else { return nil }
        skipWhitespace()
        guard take(UInt8(ascii: ":")) else { return nil }
        skipWhitespace()
        return value().map { JSONTextNode.Member(key: key, value: $0) }
    }

    private mutating func string() -> Range<Int>? {
        let start = index
        guard take(UInt8(ascii: "\"")) else { return nil }
        while let byte = current {
            index += byte == UInt8(ascii: "\\") ? 2 : 1
            if byte == UInt8(ascii: "\"") { return start..<index }
        }
        return nil
    }
}
