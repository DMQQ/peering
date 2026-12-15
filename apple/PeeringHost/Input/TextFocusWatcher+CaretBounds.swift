import ApplicationServices
import Foundation
import PeeringKit
import RemoteCore

/// Where a field's text sits on screen, as its app reports it.
nonisolated extension TextFocusWatcher {
    /// The insertion point in screen coordinates, from the first stretch beside it whose bounds the app answers. See ``CaretProbe``.
    static func measuredCaret(of element: AXUIElement, selection: CFRange, text: String?) -> CGPoint? {
        for probe in CaretProbe.probes(location: selection.location, length: selection.length, text: text) {
            if let bounds = bounds(of: element, location: probe.location, length: probe.length) {
                return CaretProbe.point(on: bounds, side: probe.side)
            }
        }
        return nil
    }

    private static func bounds(of element: AXUIElement, location: Int, length: Int) -> CGRect? {
        var range = CFRange(location: location, length: length)
        var bounds: CFTypeRef?
        guard let ranged = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(
                  element, kAXBoundsForRangeParameterizedAttribute as CFString, ranged, &bounds
              ) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID()
        else { return nil }
        var found = CGRect.zero
        AXValueGetValue(bounds as! AXValue, .cgRect, &found)
        return found.height > 0 ? found : nil
    }

    static func frameRect(of element: AXUIElement) -> CGRect? {
        var frame: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFrame" as CFString, &frame) == .success,
              let frame, CFGetTypeID(frame) == AXValueGetTypeID()
        else { return nil }
        var found = CGRect.zero
        AXValueGetValue(frame as! AXValue, .cgRect, &found)
        return found.height > 0 ? found : nil
    }

    static func normalized(_ point: CGPoint, by transform: InputTransform) -> NormalizedPoint? {
        let normalized = transform.normalizedPoint(fromGlobal: point)
        return (0...1).contains(normalized.x) && (0...1).contains(normalized.y) ? normalized : nil
    }
}
