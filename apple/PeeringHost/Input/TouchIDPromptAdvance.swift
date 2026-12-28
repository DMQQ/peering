import ApplicationServices
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

/// The Mac's Touch ID dialog asks "Use Password…" or Cancel before it has a password field, so typed keys land on a button. Pressing the button that is not Cancel gets to the field.
enum TouchIDPromptAdvance {
    private static let owner = "coreautha"

    /// Presses the button and brings the dialog forward. False when it has no such button or would not be pressed.
    static func pressUsePassword(of dialog: TouchIDDialog) -> Bool {
        let app = AXUIElementCreateApplication(dialog.processID)
        guard let windows = app.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return false }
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
            return true
        }
        return false
    }

    /// Whether the keyboard is in the dialog's process, so what is typed reaches its field and no other app.
    static func hasKeyboard(_ dialog: TouchIDDialog) -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
        guard let focused = systemWide.attribute(kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return false }
        var focusedPID: pid_t = 0
        // The type id was checked above; a CF type cannot be cast conditionally.
        return AXUIElementGetPid(focused as! AXUIElement, &focusedPID) == .success && focusedPID == dialog.processID
    }

    /// Reads the whole list of windows on screen, so it is asked by ``TouchIDDialogWatch`` and not for each key.
    static func dialogOnScreen() -> TouchIDDialog? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for info in list where info[kCGWindowOwnerName as String] as? String == owner {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary),
                  bounds.width >= 120, bounds.height >= 80
            else { continue }
            return TouchIDDialog(processID: pid, windowID: number)
        }
        return nil
    }
}
