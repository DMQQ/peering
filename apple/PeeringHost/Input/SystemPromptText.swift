import ApplicationServices
import RemoteCore

/// The words of a system password or Touch ID dialog, read through Accessibility, so the phone can say what the password approves.
enum SystemPromptText {
    static func read(ownerPID: pid_t) -> String? {
        guard ownerPID > 0 else { return nil }
        let app = AXUIElementCreateApplication(ownerPID)
        // Read from the main actor: a dialog process that stopped answering would otherwise hold it for the default six seconds.
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let windows = app.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        let lines = windows
            .flatMap { $0.descendants(role: kAXStaticTextRole as String, depth: 8) }
            .compactMap { $0.attribute(kAXValueAttribute) as? String }
        return SystemPromptWindow.text(from: lines)
    }
}
