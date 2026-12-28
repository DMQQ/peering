import PeeringKit
import RemoteCore
import UIKit

extension SessionModel {
    var activeSession: MacSession? {
        guard let activeSessionID else { return nil }
        return sessions.first { $0.id == activeSessionID }
    }

    /// Not `sessions`: an ended session is kept until the next arrives so its failure can be read, and it is not a tab.
    var openSessions: [MacSession] { sessions.filter(\.isLive) }

    var hasOpenSession: Bool { !openSessions.isEmpty }

    /// The Mac on screen, for events that are not about one session in particular. See ``HostBuild/carriedByEvents(ofActiveSession:isOpen:)``.
    var hostBuildForEvents: HostBuild? {
        HostBuild.carriedByEvents(ofActiveSession: activeSession?.telemetry.hostBuild, isOpen: activeSession?.isLive == true)
    }

    /// The phase carries it, and the picker needs it: otherwise an instantly failed connection looks like a button that did nothing.
    var failureCause: ClientSession.FailureCause? { activeSession?.failureCause }

    var failureMessage: String? {
        if case .failed(let message) = phase { return message }
        return nil
    }

    /// The one thing that can turn a feature off outright: it promises the Mac's device ID and connection times never reach a server, keepable only if this gates every dial (`openMac`, `reconnectToLastHost`, `resumeIfNeeded`, `pairWithRemoteMac`).
    /// Read through `object(forKey:)` so unset is distinguishable from off: the default is on.
    var allowsRelay: Bool {
        UserDefaults.standard.object(forKey: PreferenceKeys.allowRelay) as? Bool ?? true
    }

    var allMacros: [Macro] { Macro.defaults(for: hostPlatform) + customMacros }

    /// The size identifies the stream, as the order a frame and its config reach the main actor cannot be relied on.
    func isReadyToPlace(of size: CGSize) -> Bool {
        let snapshot = renderer.currentSnapshot
        return snapshot.configGeneration > 0
            && snapshot.readyGeneration == snapshot.configGeneration
            && snapshot.pixelWidth == Int(size.width)
            && snapshot.pixelHeight == Int(size.height)
    }

    /// Closing alone is not enough: a failed attempt during a resume is swallowed, so the phase can be left on a connecting state with nothing behind it.
    func dismissSpentAllowance() {
        isShowingSpentAllowance = false
        if phase.holdsSession, phase != .ready {
            disconnect()
        }
    }

    /// Whether this phone holds the ID it says hello with. A launch before the first unlock cannot read it and holds none (see `DeviceIdentity.loadOrCreate`), so it is asked for again here: by the time anything is dialled or the app is in front, it can usually be read.
    @discardableResult
    func deviceIDIsRead() -> Bool {
        if device.id.isEmpty { device = DeviceIdentity.loadOrCreate(defaultName: Self.defaultDeviceName) }
        return !device.id.isEmpty
    }

    static var defaultDeviceName: String {
        // UIDevice.current.name needs Apple approval for the custom name entitlement on iOS 16+, so
        // fall back to a recognisable-enough label until the user sets one in Settings.
        let name = UIDevice.current.name
        if name.lowercased() == "iphone" || name.lowercased() == "ipad" {
            return UIDevice.current.localizedModel + " (" + UIDevice.current.systemVersion + ")"
        }
        return name
    }
}
