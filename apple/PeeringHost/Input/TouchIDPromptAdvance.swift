import ApplicationServices
import CoreGraphics
import Foundation

/// The Mac's Touch ID dialog asks "Use Password…" or Cancel before it has a password field, so typed keys land on a button. Pressing the button that is not Cancel gets to the field.
enum TouchIDPromptAdvance {
    private static let owner = "coreautha"
    private static let lock = NSLock()
    private nonisolated(unsafe) static var advancedWindow: CGWindowID?

    /// True when the button was pressed and the dialog needs a moment to swap its contents. One press per dialog: a dialog that stays after it is not pressed again for every key.
    static func pressUsePassword() -> Bool {
        guard let dialog = frontDialog() else { return false }
        let alreadyPressed = lock.withLock { () -> Bool in
            if advancedWindow == dialog.window { return true }
            advancedWindow = dialog.window
            return false
        }
        guard !alreadyPressed else { return false }

        let app = AXUIElementCreateApplication(dialog.pid)
        guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] else { return false }
        for window in windows {
            // Not by title: the button's words are in the Mac's language, and Cancel is the one button every dialog names.
            guard let cancel = attribute(window, kAXCancelButtonAttribute) else { continue }
            let other = buttons(in: window, depth: 0).first { !CFEqual($0, cancel as CFTypeRef) }
            if let other, AXUIElementPerformAction(other, kAXPressAction as CFString) == .success { return true }
        }
        return false
    }

    private static func frontDialog() -> (pid: pid_t, window: CGWindowID)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for info in list where info[kCGWindowOwnerName as String] as? String == owner {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary),
                  bounds.width >= 120, bounds.height >= 80
            else { continue }
            return (pid, number)
        }
        return nil
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func buttons(in element: AXUIElement, depth: Int) -> [AXUIElement] {
        guard depth < 6, let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return [] }
        return children.flatMap { child -> [AXUIElement] in
            let role = attribute(child, kAXRoleAttribute) as? String
            return (role == kAXButtonRole as String ? [child] : []) + buttons(in: child, depth: depth + 1)
        }
    }
}
