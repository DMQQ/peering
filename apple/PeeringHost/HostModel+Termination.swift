import AppKit
import Foundation
import PeeringKit

extension HostModel {
    /// Everything on is taken back in ``SessionEffect``'s order, the `pmset disablesleep` this app set included, since it outlives the process.
    /// Synchronous: there is no later to finish an await.
    func prepareForTermination() {
        virtualDisplays.refuseNewDisplaysForQuit()
        publishHostWidgetState(listening: false)
        undoSessionEffects(for: .quit)
        textFocusWatcher.finishStopping(within: .milliseconds(500))
    }

    /// Quitting ends the phones' Live Activity cards before the process goes. False when there is nothing to wait for, and `completion` is then not called.
    func endLiveActivitiesForTermination(completion: @escaping @Sendable () -> Void) -> Bool {
        guard let server else { return false }
        server.endLiveActivities(completion: completion)
        return true
    }
}
