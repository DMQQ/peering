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
        /// Spaces between the stretch measured and the insertion point, for a stretch found by looking back past them.
        public let skippedSpaces: Int

        public init(location: Int, length: Int, side: Side, skippedSpaces: Int = 0) {
            self.location = location
            self.length = length
            self.side = side
            self.skippedSpaces = skippedSpaces
        }
    }

    /// `text` is the field's text when it could be read, to tell where a line ends; its offsets are UTF-16, as the selection's are.
    /// `isPastLineEnd` says the app put the insertion point on a line whose drawn characters end before it, so its offset ran on to the next line's start.
    public static func probes(location: Int, length: Int, text: String?, isPastLineEnd: Bool = false) -> [Probe] {
        guard location >= 0 else { return [] }
        // Typing replaces a selection, so the insertion point is where it begins.
        if length > 0 {
            return [Probe(location: location, length: 1, side: .before), Probe(location: location, length: length, side: .before)]
        }
        // Terminal does this for a cursor after a space the program never drew. The line break before the offset spans from the drawn text's end to the window's edge:
        // measured from its far side, the caret went to the edge and the phone's picture slid the typing out of view. The cursor is at least a cell past the break's start.
        if isPastLineEnd, location > 0 {
            return [Probe(location: location - 1, length: 1, side: .before, skippedSpaces: 1)]
        }
        let utf16 = text.map { $0 as NSString }
        var probes: [Probe] = []
        // A space is measured badly: apps give a trailing one an empty or misplaced rect, which sent the picture to the field's edge until the next character. The last letter before the spaces is measured instead.
        if let utf16, let letter = letterBeforeSpaces(utf16, location: location) {
            probes.append(Probe(location: letter, length: 1, side: .after, skippedSpaces: location - 1 - letter))
        }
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
    /// Each space skipped is taken to be a third of the line's height wide: close enough to keep the picture still, which an exact width would not improve on.
    public static func point(on bounds: CGRect, side: Side, skippingSpaces skipped: Int = 0) -> CGPoint {
        let edge = side == .before ? bounds.minX : bounds.maxX
        return CGPoint(x: edge + CGFloat(skipped) * bounds.height / 3, y: bounds.midY)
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

    /// The offset of the last character that is not a space, when the character just before `location` is one; nil when it is not, or when only spaces or a line break lie behind it.
    private static func letterBeforeSpaces(_ text: NSString, location: Int) -> Int? {
        guard location > 0, location <= text.length, isSpace(text, at: location - 1) else { return nil }
        var offset = location - 1
        while offset >= 0, isSpace(text, at: offset) { offset -= 1 }
        guard offset >= 0, !isLineBreak(text, at: offset) else { return nil }
        return offset
    }

    private static func isSpace(_ text: NSString, at offset: Int) -> Bool {
        [0x20, 0x09, 0xA0].contains(text.character(at: offset))
    }

    private static func isLineBreak(_ text: NSString, at offset: Int) -> Bool {
        guard offset < text.length else { return false }
        return [0x0A, 0x0D, 0x2028, 0x2029].contains(text.character(at: offset))
    }
}
