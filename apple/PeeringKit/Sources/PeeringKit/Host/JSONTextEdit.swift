import Foundation

/// One replacement in a document's bytes.
struct JSONTextEdit {
    let range: Range<Int>
    let replacement: [UInt8]

    /// Nil when two edits overlap, which a sound plan never asks for.
    static func apply(_ edits: [JSONTextEdit], to bytes: [UInt8]) -> [UInt8]? {
        var result = bytes
        var ceiling = bytes.count
        for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
            guard edit.range.upperBound <= ceiling else { return nil }
            result.replaceSubrange(edit.range, with: edit.replacement)
            ceiling = edit.range.lowerBound
        }
        return result
    }

    /// Takes children out of an object or an array together with the comma that joined them to a neighbour, so what stays reads as it was written.
    static func removing(_ removed: Set<Int>, from container: JSONTextNode) -> [JSONTextEdit] {
        let children = container.children
        guard !removed.isEmpty else { return [] }
        if removed.count == children.count {
            return [JSONTextEdit(range: container.range.lowerBound + 1..<container.range.upperBound - 1, replacement: [])]
        }
        var edits: [JSONTextEdit] = []
        var index = 0
        while index < children.count {
            guard removed.contains(index) else {
                index += 1
                continue
            }
            var last = index
            while removed.contains(last + 1) { last += 1 }
            // The first child has no comma before it, so the one after it goes instead.
            let range = index == 0
                ? children[0].lowerBound..<children[last + 1].lowerBound
                : children[index - 1].upperBound..<children[last].upperBound
            edits.append(JSONTextEdit(range: range, replacement: []))
            index = last + 1
        }
        return edits
    }
}

/// A value to be written into a document.
indirect enum JSONTextValue {
    case string(String)
    case number(Int)
    case array([JSONTextValue])
    case object([(String, JSONTextValue)])
}

/// A child to add to an array or to an object.
enum JSONTextItem {
    case element(JSONTextValue)
    case member(String, JSONTextValue)
}

/// How a document is laid out, read from the document so that what is added looks like what is there.
struct JSONTextStyle {
    /// One level of indentation.
    let indent: String
    /// Empty for a document written on one line, where what is added stays on that line too.
    let lineBreak: String

    static let standard = JSONTextStyle(indent: "  ", lineBreak: "\n")

    static func of(_ root: JSONTextNode, in bytes: [UInt8]) -> JSONTextStyle {
        guard let first = root.children.first else { return standard }
        let gap = bytes[root.range.lowerBound + 1..<first.lowerBound]
        guard let lineFeed = gap.lastIndex(of: 0x0A) else { return JSONTextStyle(indent: "", lineBreak: "") }
        let lineBreak = lineFeed > gap.startIndex && bytes[lineFeed - 1] == 0x0D ? "\r\n" : "\n"
        let memberIndent = String(decoding: gap[(lineFeed + 1)...], as: UTF8.self)
        let rootIndent = lineIndent(at: root.range.lowerBound, in: bytes)
        let indent = memberIndent.hasPrefix(rootIndent) ? String(memberIndent.dropFirst(rootIndent.count)) : memberIndent
        return JSONTextStyle(indent: indent.isEmpty ? standard.indent : indent, lineBreak: lineBreak)
    }

    /// Adds items after the last child of an object or an array, or fills an empty one.
    func appending(_ items: [JSONTextItem], to container: JSONTextNode, in bytes: [UInt8]) -> JSONTextEdit {
        let outer = lineBreak.isEmpty ? "" : Self.lineIndent(at: container.range.lowerBound, in: bytes)
        let lines = lines(of: items, inside: outer)
        if let last = container.children.last {
            let text = lines.map { "," + lineBreak + $0 }.joined()
            return JSONTextEdit(range: last.upperBound..<last.upperBound, replacement: Array(text.utf8))
        }
        let inside = container.range.lowerBound + 1..<container.range.upperBound - 1
        return JSONTextEdit(range: inside, replacement: Array(block(lines, closingAt: outer).utf8))
    }

    private func lines(of items: [JSONTextItem], inside outer: String) -> [String] {
        let inner = lineBreak.isEmpty ? "" : outer + indent
        return items.map { item in
            switch item {
            case .element(let value): inner + text(of: value, indentedBy: inner)
            case .member(let key, let value): inner + Self.quoted(key) + (lineBreak.isEmpty ? ":" : ": ") + text(of: value, indentedBy: inner)
            }
        }
    }

    private func block(_ lines: [String], closingAt outer: String) -> String {
        lines.isEmpty ? "" : lineBreak + lines.joined(separator: "," + lineBreak) + lineBreak + outer
    }

    private func text(of value: JSONTextValue, indentedBy outer: String) -> String {
        switch value {
        case .string(let string): Self.quoted(string)
        case .number(let number): String(number)
        case .array(let elements): "[" + block(lines(of: elements.map(JSONTextItem.element), inside: outer), closingAt: outer) + "]"
        case .object(let members): "{" + block(lines(of: members.map(JSONTextItem.member), inside: outer), closingAt: outer) + "}"
        }
    }

    /// The spaces and tabs that open the line a byte is on.
    private static func lineIndent(at offset: Int, in bytes: [UInt8]) -> String {
        var start = offset
        while start > 0, bytes[start - 1] != 0x0A { start -= 1 }
        return String(decoding: bytes[start..<offset].prefix { $0 == 0x20 || $0 == 0x09 }, as: UTF8.self)
    }

    private static func quoted(_ string: String) -> String {
        var text = "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": text += "\\\""
            case "\\": text += "\\\\"
            case _ where scalar.value < 0x20: text += String(format: "\\u%04x", scalar.value)
            default: text.unicodeScalars.append(scalar)
            }
        }
        return text + "\""
    }
}
