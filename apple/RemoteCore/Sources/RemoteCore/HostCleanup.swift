import Foundation

/// What taking the Mac host off a Mac consists of, as data, so the pieces that run as root or delete files are checked before anything runs them.
public enum HostCleanup {
    /// `tccutil reset All <bundle id>`: Accessibility, Screen Recording and every other grant the app was given, in the user's own privacy database.
    public static func permissionResetArguments(bundleID: String) -> [String] {
        ["reset", "All", bundleID]
    }

    /// One administrator prompt for everything root owns. The setting goes back to normal before the rule that lets the app change it is removed, so a failure half way never leaves a Mac that cannot sleep and has nothing left to undo it. The daily wake is cancelled last, and only when the app set one: `pmset repeat cancel` would also drop a schedule the user made themselves.
    public static func sleepUndoScript(cancellingDailyWake: Bool) -> String {
        let removal = LidCloseSleep.removeScript()
        return cancellingDailyWake ? removal + "\n" + LidCloseSleep.cancelScheduleCommand : removal
    }

    /// Everything the app writes under the user's Library, listed so a cleanup does not need a search to find it.
    public static func leftovers(bundleID: String, library: URL) -> [URL] {
        [
            library.appendingPathComponent("Application Support/\(bundleID)", isDirectory: true),
            library.appendingPathComponent("Caches/\(bundleID)", isDirectory: true),
            library.appendingPathComponent("HTTPStorages/\(bundleID)", isDirectory: true),
            library.appendingPathComponent("Saved Application State/\(bundleID).savedState", isDirectory: true),
            library.appendingPathComponent("Preferences/\(bundleID).plist"),
        ]
    }

    /// Run after the app has quit, because a running app writes its preferences back as it exits.
    public static func afterQuitScript(bundleID: String, leftovers: [URL]) -> String {
        let removals = leftovers.map { "/bin/rm -rf -- \(LidCloseSleep.quoted($0.path))" }
        return (["/bin/sleep 2", "/usr/bin/defaults delete \(LidCloseSleep.quoted(bundleID)) 2>/dev/null"] + removals + ["/usr/bin/true"])
            .joined(separator: "\n")
    }
}
