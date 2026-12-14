import Foundation
import PeeringKit

/// The Macs still owed a "forget this phone's push token", kept across a relaunch, and when each was last tried.
@MainActor
final class PushForgetDebtStore {
    static let shared = PushForgetDebtStore()

    private let defaults: UserDefaults
    private var debt: PushForgetDebt
    private var lastAttempt: [String: Date] = [:]
    private var inFlight: Set<String> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        debt = PushForgetDebt(data: defaults.data(forKey: PreferenceKeys.pendingPushForgets))
    }

    var current: PushForgetDebt { debt }

    func owe(_ hostID: String) {
        debt.owe(hostID)
        save()
    }

    func clear(_ hostID: String) {
        guard debt.owes(hostID) else { return }
        debt.clear(hostID)
        save()
    }

    func lastAttempt(of hostID: String) -> Date? { lastAttempt[hostID] }

    /// False when a delivery to this Mac is already running. Stamps the attempt so the policy's minute starts now.
    func beginAttempt(_ hostID: String, now: Date) -> Bool {
        guard inFlight.insert(hostID).inserted else { return false }
        lastAttempt[hostID] = now
        return true
    }

    func endAttempt(_ hostID: String) {
        inFlight.remove(hostID)
    }

    private func save() {
        if let data = debt.encoded() { defaults.set(data, forKey: PreferenceKeys.pendingPushForgets) }
    }
}
