import Foundation
import os

/// One host setting: its key, its type and its default, over whichever suite ``HostDefaults`` was given.
///
/// Something stored that cannot be read as the type is not nothing: the default is used, the stored value stays where it is, and only a write replaces it.
public struct HostPreference<Value: HostPreferenceValue> {
    public let key: String
    private let fallback: Value
    private let defaults: UserDefaults
    private let read: (UserDefaults, String) -> Value?
    private let reports: UnreadableReports

    init(
        key: String,
        default fallback: Value,
        defaults: UserDefaults,
        reports: UnreadableReports,
        read: @escaping (UserDefaults, String) -> Value? = { Value.stored(under: $1, in: $0) }
    ) {
        self.key = key
        self.fallback = fallback
        self.defaults = defaults
        self.reports = reports
        self.read = read
    }

    public var value: Value {
        guard defaults.object(forKey: key) != nil else { return fallback }
        if let value = read(defaults, key) { return value }
        reports.report(UnreadableStoredValue(key: key, byteCount: 0, reason: .typeMismatch))
        return fallback
    }

    public func set(_ value: Value) {
        if let form = value.storedForm {
            defaults.set(form, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func remove() {
        defaults.removeObject(forKey: key)
    }
}

/// Says once per key that a stored value could not be read: a setting read on a clock would otherwise repeat it every minute.
final class UnreadableReports: Sendable {
    private let reported = OSAllocatedUnfairLock(initialState: Set<String>())
    private let sink: @Sendable (UnreadableStoredValue) -> Void

    init(sink: @escaping @Sendable (UnreadableStoredValue) -> Void) {
        self.sink = sink
    }

    func report(_ unreadable: UnreadableStoredValue) {
        guard reported.withLock({ $0.insert(unreadable.key).inserted }) else { return }
        sink(unreadable)
    }
}
