import ApplicationServices
import CoreGraphics
import PeeringKit
import RemoteCore

/// One app's windows, asked and moved through Accessibility. Every call waits for that app to answer, so all of this runs inside ``Accessibility/ask(_:_:)``.
struct ApplicationWindows: Sendable {
    enum ActionResult: Sendable {
        case done
        case windowNotFound
        case buttonMissing
    }

    let pid: pid_t

    func bringForward() {
        AXUIElementSetAttributeValue(Accessibility.application(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// Whether the window was found.
    func raise(_ windowID: CGWindowID) -> Bool {
        guard let window = window(windowID) else { return false }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(Accessibility.application(pid), kAXFocusedWindowAttribute as CFString, window)
        return true
    }

    func showMinimized() {
        for window in all() { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
    }

    func perform(_ action: WindowAction, on windowID: CGWindowID) -> ActionResult {
        guard let window = window(windowID) else { return .windowNotFound }
        let buttonAttribute = switch action {
        case .close: kAXCloseButtonAttribute
        case .minimize: kAXMinimizeButtonAttribute
        case .zoom: kAXZoomButtonAttribute
        }
        if let button = window.attribute(buttonAttribute), CFGetTypeID(button) == AXUIElementGetTypeID() {
            // The type id was checked above; a CF type cannot be cast conditionally.
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        } else if action == .minimize {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        } else {
            return .buttonMissing
        }
        return .done
    }

    /// Moves every window that can be moved onto the display with these bounds. False while the app has no window yet.
    func move(onto bounds: CGRect) -> Bool {
        let windows = all()
        guard !windows.isEmpty else { return false }
        for (index, window) in windows.enumerated() {
            var settable: DarwinBoolean = false
            guard AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable) == .success,
                  settable.boolValue
            else { continue }
            let size = Self.size(of: window) ?? .zero
            // Cascaded so windows do not stack, and clamped so a window sized for the Mac does not spill off a small virtual display.
            let offset = CGFloat(index) * 24
            Self.place(window, at: CGPoint(
                x: min(bounds.minX + 40 + offset, max(bounds.minX, bounds.maxX - size.width)),
                y: min(bounds.minY + 40 + offset, max(bounds.minY, bounds.maxY - size.height))
            ))
        }
        return true
    }

    /// Brings the windows on a display inside the part of it that is free.
    func fit(into usable: CGRect, of display: CGRect) {
        for window in all() {
            guard let frame = Self.frame(of: window), display.intersects(frame),
                  var fitted = WindowFit.fitted(frame, into: usable)
            else { continue }
            if let size = AXValueCreate(.cgSize, &fitted.size) { AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size) }
            Self.place(window, at: fitted.origin)
        }
    }

    private func all() -> [AXUIElement] {
        Accessibility.application(pid).attribute(kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    /// Found by frame: the Accessibility window identifier is not the window server's, but both agree on the frame (points, top-left origin).
    /// Falling back to name: a window not yet placed is at its creation frame.
    private func window(_ windowID: CGWindowID) -> AXUIElement? {
        let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]])?.first
        guard let info, let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let target = CGRect(dictionaryRepresentation: bounds)
        else { return nil }
        let windows = all()
        let byFrame = windows.first { window in
            guard let frame = Self.frame(of: window) else { return false }
            // Half a point of slack: neither API rounds a window's edges the same way, and the same
            // window read twice is otherwise two different rectangles.
            return abs(frame.minX - target.minX) < 0.5
                && abs(frame.minY - target.minY) < 0.5
                && abs(frame.width - target.width) < 0.5
                && abs(frame.height - target.height) < 0.5
        }
        if let byFrame { return byFrame }
        guard let name = info[kCGWindowName as String] as? String, !name.isEmpty else { return nil }
        let named = windows.filter { $0.attribute(kAXTitleAttribute) as? String == name }
        // Only when it is unambiguous: two windows with the same name are two windows this
        // cannot tell apart, and raising the wrong one is worse than raising neither.
        return named.count == 1 ? named[0] : nil
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = window.attribute(kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = size(of: window)
        else { return nil }
        var origin = CGPoint.zero
        // The type id was checked above; a CF type cannot be cast conditionally.
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        return CGRect(origin: origin, size: size)
    }

    private static func size(of window: AXUIElement) -> CGSize? {
        guard let value = window.attribute(kAXSizeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &size)
        return size
    }

    private static func place(_ window: AXUIElement, at origin: CGPoint) {
        var origin = origin
        guard let value = AXValueCreate(.cgPoint, &origin) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }
}
