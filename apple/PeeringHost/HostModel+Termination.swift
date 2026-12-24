import AppKit
import Foundation

extension HostModel {
    /// pmset -a disablesleep 1 outlives the process, so it is restored here (only if this app set it).
    /// Synchronous: there is no later to finish an await.
    func prepareForTermination() {
        virtualDisplayTeardownDepth += 1
        publishHostWidgetState(listening: false)
        server?.closeConnectionsForQuit()
        // First: the window server collecting a virtual display at exit is an undocumented courtesy.
        virtualDisplayCreationGeneration &+= 1
        removeAllManagedVirtualDisplays()
        // Before the restore, so a check in flight cannot put the switch back on.
        batteryWatchdog?.cancel()
        batteryWatchdog = nil
        restoreSleepDisabledIfOurs()
        largerText.restoreForTermination()
    }

    /// Quitting ends the phones' Live Activity cards before the process goes. False when there is nothing to wait for, and `completion` is then not called.
    func endLiveActivitiesForTermination(completion: @escaping @Sendable () -> Void) -> Bool {
        guard let server else { return false }
        server.endLiveActivities(completion: completion)
        return true
    }
}
