import PeeringKit

/// A paired Mac tapped while nothing could reach it. The rule is ``MacWait``; this keeps its timer.
extension SessionModel {
    func waitStatus(ofHost hostID: String) -> MacWait.Status? {
        macWait.status(of: hostID)
    }

    func waitForMac(hostID: String) {
        let deadline = macWait.begin(hostID: hostID, at: .now)
        macWaitTimer?.cancel()
        macWaitTimer = Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.macWait.timeRanOut(at: .now)
        }
    }

    /// Also takes down the line a wait ended on.
    func stopWaitingForMac() {
        macWaitTimer?.cancel()
        macWaitTimer = nil
        macWait.clear()
    }
}
