import AppKit
import ApplicationServices
import PeeringKit

/// Asks other apps to show their text fields, and takes the asking back. Used on the text focus watcher's queue only.
struct ExposedTrees {
    private var ledger = AccessibilityFlagLedger()

    private static let chromiumBrowsers: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
        "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "org.chromium.Chromium",
    ]

    mutating func expose(_ pid: pid_t) {
        // Our own app would answer on this thread. See ``OwnWindows``.
        guard pid != getpid() else { return }
        let app = Accessibility.application(pid)
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        let raised = ledger.expose(pid, isChromiumBrowser: Self.chromiumBrowsers.contains(bundle), at: .now) { flag in
            app.attribute(flag.rawValue) as? Bool
        }
        // The answer says nothing: an app that took a switch still answered with an error (-25208), so each one sent is one to turn off.
        for flag in raised { AXUIElementSetAttributeValue(app, flag.rawValue as CFString, kCFBooleanTrue) }
    }

    /// Notes the apps in use now, and gives back the ones left long ago.
    mutating func tend(using processes: [pid_t]) {
        ledger.inUse(processes, at: .now)
        turnOff(ledger.takeIdle(at: .now, screenReaderRuns: NSWorkspace.shared.isVoiceOverEnabled))
    }

    mutating func giveBackAll() {
        turnOff(ledger.takeAll(screenReaderRuns: NSWorkspace.shared.isVoiceOverEnabled))
    }

    private func turnOff(_ settings: [AccessibilityFlagLedger.Setting]) {
        for setting in settings {
            AXUIElementSetAttributeValue(Accessibility.application(setting.process), setting.flag.rawValue as CFString, kCFBooleanFalse)
        }
    }
}
