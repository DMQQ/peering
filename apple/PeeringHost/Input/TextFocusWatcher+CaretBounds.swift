import ApplicationServices
import Foundation
import PeeringKit
import RemoteCore

/// Where a field's text sits on screen, as its app reports it.
nonisolated extension TextFocusWatcher {
    /// The insertion point, from the first way of measuring it that the app answers with a point on the picture: a stretch of text beside it (see ``CaretProbe``), then the selected text markers.
    /// A point off the picture is passed over rather than taken: after a select-all in a field whose text had scrolled sideways, its first character was off screen.
    static func measuredCaret(of element: AXUIElement, selection: CFRange, text: String?, by transform: InputTransform) -> NormalizedPoint? {
        let isPastLineEnd = text == nil && selection.length == 0 && insertionRunsPastItsLine(element, location: selection.location)
        for probe in CaretProbe.probes(location: selection.location, length: selection.length, text: text, isPastLineEnd: isPastLineEnd) {
            if let bounds = bounds(of: element, location: probe.location, length: probe.length),
               let point = normalized(CaretProbe.point(on: bounds, side: probe.side, skippingSpaces: probe.skippedSpaces), by: transform) {
                return point
            }
        }
        return markerBounds(of: element)
            .flatMap { CaretProbe.point(onMarkerBounds: $0, isCollapsed: selection.length == 0) }
            .flatMap { normalized($0, by: transform) }
    }

    /// Whether the insertion point's offset lies on a later line than the one the app says the insertion point is on. Terminal's text holds only what it has drawn,
    /// so a cursor after a space never drawn has no offset on its own line, while its line number is still right.
    private static func insertionRunsPastItsLine(_ element: AXUIElement, location: Int) -> Bool {
        var named: CFTypeRef?
        var found: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXInsertionPointLineNumberAttribute as CFString, &named) == .success,
              let insertionLine = named as? Int,
              AXUIElementCopyParameterizedAttributeValue(element, kAXLineForIndexParameterizedAttribute as CFString, location as CFNumber, &found) == .success,
              let offsetLine = found as? Int
        else { return false }
        return offsetLine > insertionLine
    }

    private static func bounds(of element: AXUIElement, location: Int, length: Int) -> CGRect? {
        var range = CFRange(location: location, length: length)
        guard let ranged = AXValueCreate(.cfRange, &range) else { return nil }
        return parameterizedRect(of: element, kAXBoundsForRangeParameterizedAttribute, for: ranged)
    }

    private static func markerBounds(of element: AXUIElement) -> CGRect? {
        var markers: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &markers) == .success, let markers else { return nil }
        return parameterizedRect(of: element, "AXBoundsForTextMarkerRange", for: markers)
    }

    private static func parameterizedRect(of element: AXUIElement, _ attribute: String, for parameter: CFTypeRef) -> CGRect? {
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &value) == .success else { return nil }
        return rect(from: value)
    }

    static func frameRect(of element: AXUIElement) -> CGRect? {
        var frame: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFrame" as CFString, &frame) == .success else { return nil }
        return rect(from: frame)
    }

    /// Only a rect with height: apps answer what they cannot measure with an empty one.
    private static func rect(from value: CFTypeRef?) -> CGRect? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var found = CGRect.zero
        AXValueGetValue(value as! AXValue, .cgRect, &found)
        return found.height > 0 ? found : nil
    }

    static func normalized(_ point: CGPoint, by transform: InputTransform) -> NormalizedPoint? {
        let normalized = transform.normalizedPoint(fromGlobal: point)
        return (0...1).contains(normalized.x) && (0...1).contains(normalized.y) ? normalized : nil
    }
}
