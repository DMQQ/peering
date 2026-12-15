import AppKit
import PeeringKit

extension ScreenCaptureSourceResolver {
    /// The apps pinned to the Mac's Dock, in its order. Synchronised first, since the Dock writes its preferences from another process and a cached copy would show an old Dock.
    static func pinnedDockApplications() -> [String] {
        let dock = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(dock)
        return DockPreferences.bundleIdentifiers(fromPersistentApps: CFPreferencesCopyAppValue("persistent-apps" as CFString, dock))
    }

    /// Every app that shows in the Dock while it runs, whether or not it has a window open.
    static func runningRegularApplications() -> [String] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
    }
}
