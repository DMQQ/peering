import ApplicationServices
import Foundation
import RemoteCore

/// Where a field's text sits on screen, as its app reports it.
nonisolated extension TextFocusWatcher {
    static func caretRect(of element: AXUIElement, selection: CFRange) -> CGRect? {
        var candidates = [selection]
        if selection.length == 0, selection.location > 0 {
            candidates.append(CFRange(location: selection.location - 1, length: 1))
        }
        for var range in candidates {
            guard let ranged = AXValueCreate(.cfRange, &range) else { continue }
            var bounds: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(
                element, kAXBoundsForRangeParameterizedAttribute as CFString, ranged, &bounds
            ) == .success, let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() {
                var found = CGRect.zero
                AXValueGetValue(bounds as! AXValue, .cgRect, &found)
                if found.height > 0 { return found }
            }
        }
        return nil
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

    static func normalized(_ rect: CGRect, by transform: InputTransform) -> NormalizedPoint? {
        let point = transform.normalizedPoint(fromGlobal: CGPoint(x: rect.midX, y: rect.midY))
        return (0...1).contains(point.x) && (0...1).contains(point.y) ? point : nil
    }
}
