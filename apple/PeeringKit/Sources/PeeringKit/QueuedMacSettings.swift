import Foundation
import RemoteCore
import os

/// Changes to the Mac itself chosen while none was connected, sent once to the next one that is. Once only: kept, they would undo on every connection whatever was since changed at the Mac.
public struct QueuedMacSettings {
    public static let key = "queuedMacSettings"
    private static let log = Logger(subsystem: "pl.dmq.peering", category: "mac-settings")

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Keeps only what belongs to the Mac: the stream is remembered by ``PhoneStreamChoices``, and an action such as sleeping now is not one to take later.
    public func add(_ patch: HostSettings) {
        let macWide = HostSettings(
            keepMacAwake: patch.keepMacAwake,
            keepAwakeOnBattery: patch.keepAwakeOnBattery,
            keepAwakeScheduleEnabled: patch.keepAwakeScheduleEnabled,
            keepAwakeStartHour: patch.keepAwakeStartHour,
            keepAwakeEndHour: patch.keepAwakeEndHour,
            keepRunningWithLidClosed: patch.keepRunningWithLidClosed
        )
        guard macWide != HostSettings() else { return }
        do {
            var merged = waiting.applying(macWide)
            // ``HostSettings/applying(_:)`` leaves the lid out: only the Mac may say that one changed.
            merged.keepRunningWithLidClosed = macWide.keepRunningWithLidClosed ?? merged.keepRunningWithLidClosed
            defaults.set(try JSONEncoder().encode(merged), forKey: Self.key)
        } catch {
            Self.log.error("the choice for the Mac was not kept: \(error.localizedDescription)")
        }
    }

    /// What is waiting, with `stream` laid over it. What waited is then forgotten.
    public func take(with stream: HostSettings = HostSettings()) -> HostSettings {
        let patch = waiting.applying(stream)
        defaults.removeObject(forKey: Self.key)
        return patch
    }

    private var waiting: HostSettings { Self.decode(defaults.data(forKey: Self.key) ?? Data()) }

    /// Reads what a view holds under ``key``.
    public static func decode(_ data: Data) -> HostSettings {
        (try? JSONDecoder().decode(HostSettings.self, from: data)) ?? HostSettings()
    }
}
