import Observation
import PeeringKit
import RemoteCore

/// Which Mac's Unlock sheet is up, and whether each Mac has had it for its current lock. Shared because a `peering://unlock` link arrives before the session it is for exists.
@Observable
@MainActor
final class MacUnlockCoordinator {
    static let shared = MacUnlockCoordinator()

    private(set) var presentedHostID: String?
    private var gates: [String: MacUnlockGate] = [:]
    private var requestedHostID: String?

    func observe(_ notice: NoticePayload?, hostID: String) {
        var gate = gates[hostID] ?? MacUnlockGate()
        var shows = gate.observe(notice)
        if requestedHostID == hostID, gate.request(notice) {
            requestedHostID = nil
            shows = true
        }
        gates[hostID] = gate
        if shows { presentedHostID = hostID }
        if !MacUnlockGate.isLocked(notice), presentedHostID == hostID { presentedHostID = nil }
    }

    func request(hostID: String) {
        requestedHostID = hostID
    }

    /// The lock overlay's Unlock button: the sheet again, however many times it was closed.
    func show(hostID: String) {
        presentedHostID = hostID
    }

    func dismiss() {
        presentedHostID = nil
    }
}
