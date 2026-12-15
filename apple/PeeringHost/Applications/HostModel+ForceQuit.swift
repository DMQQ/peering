import AppKit
import os

private let forceQuitLog = Logger(subsystem: "pl.dmq.peering.host", category: "applications")

extension HostModel {
    /// Every regular copy of the app, as Force Quit in the Mac's Dock does, which asks nothing either. Never this app: the phone would be cut off from the Mac.
    func forceQuitApplication(bundleIdentifier: String) {
        guard bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { $0.activationPolicy == .regular }
        for application in running where !application.forceTerminate() {
            forceQuitLog.error("could not force quit \(bundleIdentifier, privacy: .public)")
        }
    }
}
