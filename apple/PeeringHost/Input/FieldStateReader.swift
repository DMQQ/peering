import AppKit
import ApplicationServices
import PeeringKit
import RemoteCore
import os

private let fieldLog = Logger(subsystem: "pl.dmq.peering.host", category: "focus")

/// Reads a field's text, selection and insertion point. Used on the text focus watcher's queue only.
struct FieldStateReader {
    /// Past this a field is a document, and sending it whole every time it changes is the wrong trade.
    private static let longestReadableText = 8000

    /// The last caret whose bounds the field answered with, forgotten when focus moves.
    private var lastExactCaret: NormalizedPoint?

    mutating func forgetCaret() {
        lastExactCaret = nil
    }

    mutating func read(_ element: AXUIElement, by transform: InputTransform?) -> FieldState {
        let isSecure = element.attribute(kAXSubroleAttribute) as? String == "AXSecureTextField"
        let text = isSecure || Self.isTerminal(element) ? nil : Self.text(of: element)
        let selection = Self.selection(of: element, text: text)
        return FieldState(
            text: text,
            selectionLocation: selection.location,
            selectionLength: selection.length,
            caret: isSecure ? nil : caret(of: element, selection: selection, text: text, by: transform)
        )
    }

    /// A terminal's one text area is its whole screen, so mirroring it fills the phone's field with the program's output.
    private static func isTerminal(_ element: AXUIElement) -> Bool {
        element.processID
            .flatMap(NSRunningApplication.init(processIdentifier:))
            .flatMap(\.bundleIdentifier)
            .map(watchedBundleIDs.contains) ?? false
    }

    private static func text(of element: AXUIElement) -> String? {
        // Asked first: copying a long document ten times a second only to drop it costs both apps.
        if let count = element.attribute(kAXNumberOfCharactersAttribute) as? Int, count > longestReadableText { return nil }
        guard let text = element.attribute(kAXValueAttribute) as? String, text.utf16.count <= longestReadableText else { return nil }
        return text
    }

    private static func selection(of element: AXUIElement, text: String?) -> CFRange {
        var selection = CFRange(location: 0, length: 0)
        if let value = element.attribute(kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() {
            // The type id was checked above; a CF type cannot be cast conditionally.
            AXValueGetValue(value as! AXValue, .cfRange, &selection)
        } else if let text {
            selection = CFRange(location: text.utf16.count, length: 0)
        }
        return selection
    }

    /// The insertion point, halfway down its line, in the picture's normalized space. See ``CaretProbe/keepsLastCaret(for:)`` for a read that misses.
    private mutating func caret(of element: AXUIElement, selection: CFRange, text: String?, by transform: InputTransform?) -> NormalizedPoint? {
        guard let transform else { return nil }
        if let measured = TextFocusWatcher.measuredCaret(of: element, selection: selection, text: text, by: transform) {
            lastExactCaret = measured
            return measured
        }
        if CaretProbe.keepsLastCaret(for: text), let lastExactCaret {
            fieldLog.debug("caret · bounds missed, kept the last")
            return lastExactCaret
        }
        return TextFocusWatcher.frameRect(of: element).flatMap { TextFocusWatcher.normalized(CaretProbe.start(of: $0), by: transform) }
    }
}
