import Foundation
import Observation
import PeeringKit
import os

private let historyLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// The connections this Mac has had, kept in UserDefaults. Which are adopted, how the list is capped and what is written is ``HostSessionHistory``'s answer; this reads the stored values and writes what it gives back.
@MainActor
@Observable
final class HostSessionHistoryStore {
    private var history: HostSessionHistory
    @ObservationIgnored private let defaults: UserDefaults

    private static let recordsKey = "Peering.sessions"
    private static let openKey = "Peering.openSessions"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        history = HostSessionHistory(
            storedRecords: defaults.data(forKey: Self.recordsKey),
            storedOpen: defaults.data(forKey: Self.openKey)
        )
        if !history.storesRecords { historyLog.error("the stored session list could not be read; it is left as it is and this run's list is not saved") }
        if !history.storesOpen { historyLog.error("the stored open sessions could not be read; they are left as they are and this run's are not saved") }
    }

    /// Newest first.
    var records: [HostSessionRecord] { history.records }

    var openSessionIDs: Set<String> { Set(history.open.keys) }

    /// The stream's running total when this client's session opened, nil when it has none open.
    func bytesAtStart(of id: String) -> Int? {
        history.open[id]?.bytesAtStart
    }

    /// The sessions a run before this one left open, oldest first, now on the list. Empty after the first call of a run.
    func adoptAbandoned() -> [HostSessionHistory.Open] {
        let adoption = history.adoptAbandoned()
        write(adoption.writes)
        return adoption.adopted
    }

    func begin(id: String, deviceName: String, bytesSent: Int?) {
        write(history.begin(id: id, deviceName: deviceName, at: Date(), bytesSent: bytesSent))
    }

    func touch(bytesSent: Int) {
        write(history.touch(at: Date(), bytesSent: bytesSent))
    }

    /// False when nothing was open for it.
    func end(id: String, bytesSent: Int?) -> Bool {
        guard let writes = history.end(id: id, at: Date(), bytesSent: bytesSent) else { return false }
        write(writes)
        return true
    }

    private func write(_ writes: HostSessionHistory.Writes) {
        if let open = writes.open { store(open, forKey: Self.openKey) }
        if let records = writes.records { store(records, forKey: Self.recordsKey) }
    }

    private func store<Value: Encodable>(_ value: Value, forKey key: String) {
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            historyLog.error("could not store \(key, privacy: .public): \(error)")
        }
    }
}
