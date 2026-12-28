import ApplicationServices
import RemoteCore

/// The words of a system password or Touch ID dialog, read through Accessibility, so the phone can say what the password approves.
enum SystemPromptText {
    static func read(ownerPID: pid_t) async -> String? {
        guard ownerPID > 0 else { return nil }
        return await Accessibility.ask(ownerPID) { words(ownerPID: ownerPID) }
    }

    private static func words(ownerPID: pid_t) -> String? {
        guard let windows = Accessibility.application(ownerPID).attribute(kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        let lines = windows
            .flatMap { $0.descendants(role: kAXStaticTextRole as String, depth: 8) }
            .compactMap { $0.attribute(kAXValueAttribute) as? String }
        return SystemPromptWindow.text(from: lines)
    }
}
