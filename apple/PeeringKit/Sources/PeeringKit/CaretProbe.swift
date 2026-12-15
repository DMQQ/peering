import CoreGraphics
import Foundation

/// Which stretches of a field's text to ask the bounds of to find its insertion point, best first, and which side of each the insertion point is on. Left to right text is assumed.
///
/// A character beside the caret comes before the empty range at it: apps answer a one-character range reliably, while an empty one, which is all an empty field or the start of a line has, Chrome answers on some reads and not others. Measuring the empty range first swung the phone's picture between the field's middle and its start.
public enum CaretProbe {
    public enum Side: Equatable, Sendable {
        /// The insertion point is just before the stretch measured.
        case before
        /// The insertion point is just after it.
        case after
    }

    public struct Probe: Equatable, Sendable {
        public let location: Int
        public let length: Int
        public let side: Side

        public init(location: Int, length: Int, side: Side) {
            self.location = location
            self.length = length
            self.side = side
        }
    }

    /// `text` is the field's text when it could be read, to tell where a line ends; its offsets are UTF-16, as the selection's are.
    public static func probes(location: Int, length: Int, text: String?) -> [Probe] {
        guard location >= 0 else { return [] }
        // Typing replaces a selection, so the insertion point is where it begins.
        if length > 0 {
            return [Probe(location: location, length: 1, side: .before), Probe(location: location, length: length, side: .before)]
        }
        let utf16 = text.map { $0 as NSString }
        var probes: [Probe] = []
        // The character before a line break's end sits on the line above the caret.
        if location > 0, utf16.map({ !isLineBreak($0, at: location - 1) }) ?? true {
            probes.append(Probe(location: location - 1, length: 1, side: .after))
        }
        if utf16.map({ location < $0.length }) ?? true {
            probes.append(Probe(location: location, length: 1, side: .before))
        }
        probes.append(Probe(location: location, length: 0, side: .before))
        return probes
    }

    /// The insertion point on the bounds an app answered for `probe`, halfway down its line.
    public static func point(on bounds: CGRect, side: Side) -> CGPoint {
        CGPoint(x: side == .before ? bounds.minX : bounds.maxX, y: bounds.midY)
    }

    /// The insertion point on the bounds of the field's selected text markers, which is all Chrome measures in a rich-text field (a contenteditable): it answers its character ranges there with an empty rect at the screen's edge.
    /// A collapsed selection's bounds are the caret itself, a line high and no wider than a hair; for an empty rich-text field Chrome gives the field's whole frame instead, which says nothing about where typing starts.
    public static func point(onMarkerBounds bounds: CGRect, isCollapsed: Bool) -> CGPoint? {
        guard bounds.height > 0, !isCollapsed || bounds.width <= 2 else { return nil }
        return CGPoint(x: bounds.minX, y: bounds.midY)
    }

    /// Whether a caret that could not be measured is taken to be the last one measured in the field: Chrome misses some reads while it lays out a keystroke, and the field's start standing in on those swung the phone's picture across the field and back.
    /// Not once the field is empty, when typing can only start at its beginning: kept, the end of the text just deleted swung the picture across the field as typing began again.
    public static func keepsLastCaret(for text: String?) -> Bool {
        text?.isEmpty != true
    }

    /// Where typing starts in a field whose text could not be measured at all, such as an empty one: just inside its leading edge, on its first line.
    public static func start(of field: CGRect) -> CGPoint {
        CGPoint(x: field.minX + min(6, field.width / 2), y: field.minY + min(12, field.height / 2))
    }

    private static func isLineBreak(_ text: NSString, at offset: Int) -> Bool {
        guard offset < text.length else { return false }
        return [0x0A, 0x0D, 0x2028, 0x2029].contains(text.character(at: offset))
    }
}
