import Observation
import PeeringKit
import RemoteCore

/// Which Mac's Unlock sheet is up, and whether each Mac has had it for its current lock. Shared because a `peering://unlock` link arrives before the session it is for exists.
@Observable
@MainActor
final class MacUnlockCoordinator {
    static let shared = MacUnlockCoordinator()

    private(set) var presentedHostID: String?
    private(set) var presentedPurpose = MacPasswordPurpose.unlock
    private var gates: [String: MacUnlockGate] = [:]
    private var requestedHostID: String?

    func observe(_ notice: NoticePayload?, hostID: String) {
        var gate = gates[hostID] ?? MacUnlockGate()
        var shows = gate.observe(notice)
        if requestedHostID == hostID, gate.request(notice) {
            requestedHostID = nil
            shows = true
        }
        let promptShows = gate.observePrompt(notice)
        gates[hostID] = gate
        if promptShows, !shows {
            presentedHostID = hostID
            presentedPurpose = .authorize
        }
        if shows {
            presentedHostID = hostID
            presentedPurpose = .unlock
        }
        // Each purpose ends with its own notice going away: a prompt answered is not an unlocked Mac.
        let finished = presentedPurpose == .authorize ? !MacUnlockGate.isAskingForPassword(notice) : !MacUnlockGate.isLocked(notice)
        if finished, presentedHostID == hostID { presentedHostID = nil }
    }

    func request(hostID: String) {
        requestedHostID = hostID
    }

    /// The lock overlay's Unlock button: the sheet again, however many times it was closed.
    func show(hostID: String) {
        presentedHostID = hostID
        presentedPurpose = .unlock
    }

    /// The password prompt's own button: the same sheet, typing into the window that asked rather than waking the lock screen.
    func showAuthorization(hostID: String) {
        presentedHostID = hostID
        presentedPurpose = .authorize
    }

    func dismiss() {
        presentedHostID = nil
    }
}
