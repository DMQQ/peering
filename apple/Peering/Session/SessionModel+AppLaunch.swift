import Foundation
import PeeringKit
import RemoteCore

extension SessionModel {
    /// The app whose picture has arrived, if it is one: the source the phone chose is not enough, since the Mac may not have built that stream yet.
    var shownApplicationBundleID: String? {
        (picture?.sourceID).flatMap { bundleIdentifier(ofSource: $0) }
    }

    /// The Mac's list first, and what was asked for where the list does not name the source yet.
    func bundleIdentifier(ofSource sourceID: String) -> String? {
        catalog?.all.first { $0.id == sourceID }?.bundleIdentifier
            ?? PendingLaunchBoard.shared.launches.bundleIdentifier(ofSource: sourceID)
    }

    func isLaunching(_ bundleIdentifier: String) -> Bool {
        PendingLaunchBoard.shared.launches.isPending(
            bundleIdentifier, shownApplication: shownApplicationBundleID, shownSourceID: picture?.sourceID, at: .now
        )
    }

    /// Asks the Mac to open or raise an app, once: a tap while that app is still pending does nothing.
    func openApplication(_ bundleIdentifier: String) {
        guard !isLaunching(bundleIdentifier) else { return }
        Analytics.featureUsed(.applicationLaunched)
        if let host = currentHostID { ApplicationUsage(hostID: host).record(bundleIdentifier) }
        PendingLaunchBoard.shared.launches.begin(bundleIdentifier, at: .now, showing: picture?.sourceID)
        send(.launchApplication(bundleIdentifier: bundleIdentifier))
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(PendingLaunches.timeout + 0.2))
            PendingLaunchBoard.shared.launches.prune(at: .now)
        }
    }

    /// Returns once the app is on screen or the wait for it has run out: what a sheet that stays up for a launch waits on.
    func untilLaunched(_ bundleIdentifier: String) async {
        while isLaunching(bundleIdentifier) {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
