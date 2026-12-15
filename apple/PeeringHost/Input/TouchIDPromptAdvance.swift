import ApplicationServices
import CoreGraphics
import Foundation
import RemoteCore

/// The Mac's Touch ID dialog asks "Use Password…" or Cancel before it has a password field, so typed keys land on a button. Pressing the button that is not Cancel gets to the field.
enum TouchIDPromptAdvance {
    private static let owner = "coreautha"
    private static let lock = NSLock()
    private nonisolated(unsafe) static var advancedWindow: CGWindowID?

    /// The dialog's process when its button was pressed and it needs a moment to swap its contents. One press per dialog: a dialog that stays after it is not pressed again for every key.
    static func pressUsePassword() -> pid_t? {
        guard let dialog = frontDialog() else { return nil }
        let alreadyPressed = lock.withLock { () -> Bool in
            if advancedWindow == dialog.window { return true }
            advancedWindow = dialog.window
            return false
        }
        guard !alreadyPressed else { return nil }

        let app = AXUIElementCreateApplication(dialog.pid)
        guard let windows = app.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        for window in windows {
            // Not by title: the words are in the Mac's language. macOS 26 names no Cancel button, so the order decides.
            let found = window.descendants(role: kAXButtonRole as String)
            let cancel = window.attribute(kAXCancelButtonAttribute)
            let cancelIndex = cancel.flatMap { cancel in found.firstIndex { CFEqual($0, cancel as CFTypeRef) } }
            guard let index = TouchIDFallbackButton.index(buttonCount: found.count, cancelIndex: cancelIndex),
                  AXUIElementPerformAction(found[index], kAXPressAction as CFString) == .success
            else { continue }
            // With another app active the dialog drew its field but did not take the keyboard, and the password went to that app.
            AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            return dialog.pid
        }
        return nil
    }

    /// Whether the keyboard is in the dialog's process, so what is typed reaches its field and no other app.
    static func hasKeyboard(_ pid: pid_t) -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
        guard let focused = systemWide.attribute(kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return false }
        var focusedPID: pid_t = 0
        // The type id was checked above; a CF type cannot be cast conditionally.
        return AXUIElementGetPid(focused as! AXUIElement, &focusedPID) == .success && focusedPID == pid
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
}
