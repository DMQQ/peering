import Foundation
import os

private let hostDefaultsLog = Logger(subsystem: "pl.dmq.peering.host", category: "defaults")

/// Everything the Mac host keeps in its preferences, by name, over one suite: the app's own, or a test's.
///
/// The keys are the ones installed hosts already hold. Changing one loses that setting on every Mac.
/// Plain values are ``HostPreference``. The stores at the end keep their own keys: the two JSON ones go through ``DefaultsSlot``.
public struct HostDefaults: @unchecked Sendable {
    public static let standard = HostDefaults(suite: .standard)

    public enum Key {
        public static let captureCodec = "captureCodec"
        public static let clientNames = "Peering.clientNames"
        public static let wakeScheduleHour = "wakeScheduleHour"
        public static let keepRunningWithLidClosed = "keepRunningWithLidClosed"
        public static let preventLidCloseSleep = "preventLidCloseSleep"
        public static let keepAwakeOnBattery = "keepAwakeOnBattery"
        public static let keepAwakeScheduleEnabled = "keepAwakeScheduleEnabled"
        public static let keepAwakeScheduleStartHour = "keepAwakeScheduleStartHour"
        public static let keepAwakeScheduleEndHour = "keepAwakeScheduleEndHour"
        public static let uploadFolders = "pl.dmq.peering.host.uploadFolders"
        public static let largerTextWhileStreaming = "largerTextWhileStreaming"
        public static let largerTextPendingRestore = "largerTextPendingRestore"
        public static let updateRemindedVersion = "updateRemindedVersion"
        public static let updateRemindedAt = "updateRemindedAt"
        public static let agentDecisionsOnlyClients = "Peering.agentDecisionsOnlyClients"
        public static let sessions = "Peering.sessions"
        public static let openSessions = "Peering.openSessions"
        /// Read and written only by the app's views, through `@AppStorage`.
        public static let hasSeenAwaySwitchesOnboarding = "pl.dmq.peering.host.hasSeenAwaySwitchesOnboarding"
        public static let hasSeenFirstConnectionOnboarding = "pl.dmq.peering.host.hasSeenFirstConnectionOnboarding"
    }

    /// Unchecked for this alone: `UserDefaults` is documented as safe from any thread and is not marked `Sendable`.
    public let suite: UserDefaults
    private let reports: UnreadableReports

    /// `report` hears of each key holding a value this build cannot read, once.
    public init(suite: UserDefaults, report: @escaping @Sendable (UnreadableStoredValue) -> Void = HostDefaults.log) {
        self.suite = suite
        reports = UnreadableReports(sink: report)
    }

    public static func log(_ unreadable: UnreadableStoredValue) {
        hostDefaultsLog.error(
            "\(unreadable.key, privacy: .public) holds a value this build cannot read (\(unreadable.reason.rawValue, privacy: .public)); it is left as it is and the default is used until the setting is changed"
        )
    }

    private func preference<Value: HostPreferenceValue>(_ key: String, default fallback: Value) -> HostPreference<Value> {
        HostPreference(key: key, default: fallback, defaults: suite, reports: reports)
    }

    // MARK: - Streaming

    /// The codec's raw value. The type and its default are the host's own: its codec enum is not this package's.
    public func captureCodec<Codec: HostPreferenceValue>(default fallback: Codec) -> HostPreference<Codec> {
        preference(Key.captureCodec, default: fallback)
    }
    public var largerTextWhileStreaming: HostPreference<Bool> { preference(Key.largerTextWhileStreaming, default: false) }
    /// The display, its own mode and the enlarged one, written while a display is held enlarged.
    public var largerTextPendingRestore: HostPreference<[String: Int]?> { preference(Key.largerTextPendingRestore, default: nil) }

    // MARK: - Paired phones

    public var clientNames: HostPreference<[String: String]> { preference(Key.clientNames, default: [:]) }
    public var agentDecisionsOnlyClients: HostPreference<[String]> { preference(Key.agentDecisionsOnlyClients, default: []) }
    /// JSON, decoded by ``HostSessionHistory``, which does not save over a list it could not read.
    public var sessions: HostPreference<Data?> { preference(Key.sessions, default: nil) }
    public var openSessions: HostPreference<Data?> { preference(Key.openSessions, default: nil) }
    public var uploadFolders: HostPreference<[String]> { preference(Key.uploadFolders, default: []) }

    // MARK: - Staying awake

    public var keepRunningWithLidClosed: HostPreference<Bool> { preference(Key.keepRunningWithLidClosed, default: false) }
    public var preventLidCloseSleep: HostPreference<Bool> { preference(Key.preventLidCloseSleep, default: false) }
    public var keepAwakeOnBattery: HostPreference<Bool> { preference(Key.keepAwakeOnBattery, default: false) }
    public var keepAwakeScheduleEnabled: HostPreference<Bool> { preference(Key.keepAwakeScheduleEnabled, default: false) }
    public var keepAwakeScheduleStartHour: HostPreference<Int> { preference(Key.keepAwakeScheduleStartHour, default: 7) }
    /// Exclusive.
    public var keepAwakeScheduleEndHour: HostPreference<Int> { preference(Key.keepAwakeScheduleEndHour, default: 23) }
    public var wakeScheduleHour: HostPreference<Int?> { preference(Key.wakeScheduleHour, default: nil) }

    // MARK: - The app

    public var updateRemindedVersion: HostPreference<String?> { preference(Key.updateRemindedVersion, default: nil) }
    public var updateRemindedAt: HostPreference<Date> { preference(Key.updateRemindedAt, default: .distantPast) }

    /// On unless a real boolean turns it off: a value of another type written by hand is not a refusal.
    public var analyticsEnabled: HostPreference<Bool> {
        HostPreference(key: PreferenceKeys.analyticsEnabled, default: true, defaults: suite, reports: reports) { defaults, key in
            defaults.object(forKey: key) as? Bool
        }
    }

    // MARK: - Stores with their own keys

    public var pushTokens: PushTokenBookStorage { PushTokenBookStorage(defaults: suite) }
    public var savedBrightness: SavedBrightnessStorage { SavedBrightnessStorage(defaults: suite) }
    public var sleepDisabledClaim: SleepDisabledClaim { SleepDisabledClaim(defaults: suite) }
}
