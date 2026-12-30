import Foundation
import RemoteCore
import os

/// What each Mac last said its settings are, for showing them while it is not connected. Leaving a Mac ends its session,
/// so the settings screen is mostly seen with none: with nothing remembered it showed every switch off, whatever the Mac had.
public struct ReportedMacSettings {
    private static let key = "reportedMacSettings"
    private static let log = Logger(subsystem: "pl.dmq.peering", category: "mac-settings")

    private let slot: DefaultsSlot<[String: HostSettings]>

    public init(defaults: UserDefaults = .standard) {
        slot = DefaultsSlot(key: Self.key, defaults: defaults)
    }

    public func settings(ofHost hostID: String) -> HostSettings? { all[hostID] }

    public func remember(_ settings: HostSettings, forHost hostID: String) {
        guard all[hostID] != settings else { return }
        store(settings, forHost: hostID)
    }

    public func forget(_ hostID: String) {
        guard all[hostID] != nil else { return }
        store(nil, forHost: hostID)
    }

    private var all: [String: HostSettings] { slot.load().value ?? [:] }

    private func store(_ settings: HostSettings?, forHost hostID: String) {
        var changed = all
        changed[hostID] = settings
        do { try slot.save(changed) } catch {
            Self.log.error("a Mac's settings were not kept: \(error.localizedDescription)")
        }
    }
}

/// What the settings screen shows for the Mac's own settings: what the connected Mac says, else a choice still waiting to be sent, else what the Mac last said.
public struct ShownMacSettings {
    private let live: HostSettings?
    private let waiting: HostSettings
    private let reported: HostSettings?

    public init(live: HostSettings?, waiting: HostSettings, reported: HostSettings?) {
        self.live = live
        self.waiting = waiting
        self.reported = reported
    }

    public subscript<Value>(_ setting: KeyPath<HostSettings, Value?>) -> Value? {
        live?[keyPath: setting] ?? waiting[keyPath: setting] ?? reported?[keyPath: setting]
    }

    /// Whether any Mac has ever said how it stands.
    public var isKnown: Bool { live != nil || reported != nil }
}
