import AppKit
import ApplicationServices

/// Reads off a terminal's text area, each bounded so a busy emulator cannot hold the caller.
extension TerminalAppWatch {
    static func tail(of element: AXUIElement, length: Int = 4_096) -> String? {
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXNumberOfCharactersAttribute as CFString, &ref) == .success,
           let count = ref as? Int {
            var range = CFRange(location: max(0, count - length), length: min(count, length))
            if let value = AXValueCreate(.cfRange, &range),
               AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, value, &ref) == .success,
               let text = ref as? String {
                return text
            }
        }
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &ref) == .success else { return nil }
        return (ref as? String).map { String($0.suffix(length)) }
    }

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &windowRef) == .success,
              let windowRef,
              CFGetTypeID(windowRef) == AXUIElementGetTypeID()
        else { return nil }
        var id: CGWindowID = 0
        guard _AXUIElementGetWindow(windowRef as! AXUIElement, &id) == .success, id != 0 else { return nil }
        return id
    }

    /// What the window this text area lives in is called.
    static func windowTitle(of element: AXUIElement) -> String? {
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &windowRef) == .success,
              let windowRef,
              CFGetTypeID(windowRef) == AXUIElementGetTypeID()
        else { return nil }

        var titleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            windowRef as! AXUIElement, kAXTitleAttribute as CFString, &titleRef
        ) == .success,
            let title = shortName(ofWindow: titleRef as? String)
        else { return nil }
        return title
    }

    /// The window's title without the emulator's own tail.
    private static func shortName(ofWindow title: String?) -> String? {
        guard let title, !title.isEmpty else { return nil }
        let gridTail = #"\s*[\u2014\u2013-]\s*\d+\s*[×x]\s*\d+\s*$"#
        guard let tail = title.range(of: gridTail, options: .regularExpression) else { return title }
        let name = String(title[title.startIndex..<tail.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}

/// Maps an Accessibility window to its window server ID. Private, and used by every window
/// manager on the Mac for want of a public equivalent; the host ships outside the App Store.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
