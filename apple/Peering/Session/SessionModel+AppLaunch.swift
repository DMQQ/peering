import Foundation
import PeeringKit
import RemoteCore

extension SessionModel {
    /// The app whose window or windows the picture is showing, if it is showing one.
    var shownApplicationBundleID: String? {
        guard let id = activeSourceID else { return nil }
        return catalog?.all.first { $0.id == id }?.bundleIdentifier
    }

    func isLaunching(_ bundleIdentifier: String) -> Bool {
        PendingLaunchBoard.shared.launches.isPending(bundleIdentifier, shownApplication: shownApplicationBundleID, at: .now)
    }

    /// Asks the Mac to open or raise an app, once: a tap while that app is still pending does nothing.
    func openApplication(_ bundleIdentifier: String) {
        guard !isLaunching(bundleIdentifier) else { return }
        if let host = currentHostID { ApplicationUsage(hostID: host).record(bundleIdentifier) }
        PendingLaunchBoard.shared.launches.begin(bundleIdentifier, at: .now)
        send(.launchApplication(bundleIdentifier: bundleIdentifier))
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(PendingLaunches.timeout + 0.2))
            PendingLaunchBoard.shared.launches.prune(at: .now)
        }
    }
}
