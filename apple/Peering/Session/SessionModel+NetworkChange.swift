import Foundation
import PeeringKit
import RemoteCore
import os

extension SessionModel {
    /// Everything a change of network sets off, and the one line it gets in the system log.
    /// Trap: each step used to log for itself, four lines a flip, and none named the interface that came or went: cellular joining and leaving beside the Wi-Fi printed the same four lines ten times in two minutes.
    func networkPathChanged() {
        let leftLANAlone = networkWatcher?.lastChangeLeftLANAlone ?? false
        dropLANSessionsWhoseNetworkLeft()
        let asked = verifyLiveSessions(inSystemLog: false)
        let paths = restartDirectPaths(lanLeftAlone: leftLANAlone, inSystemLog: false)
        networkPathChangedForLANUpgrade()
        let context = networkContext
        let change = networkWatcher?.lastChangeText ?? context.interface
        let offLAN = sessions.filter { $0.phase == .ready && $0.sessionPath?.isOnLAN != true }.count
        sessionLog.notice("""
            network changed: \(change, privacy: .public) · expensive \(context.isExpensive, privacy: .public) \
            · constrained \(context.isConstrained, privacy: .public) · change \(context.pathChanges, privacy: .public) \
            · wifi or cable \(leftLANAlone ? "left alone" : "touched", privacy: .public) \
            · \(asked, privacy: .public) session(s) asked to answer, \(paths.kept, privacy: .public) left on their path, \
            \(paths.restarted, privacy: .public) restarting the direct path, \(offLAN, privacy: .public) off the LAN
            """)
    }
}
