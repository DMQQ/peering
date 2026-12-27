import Foundation
import os

private let storedValueLog = Logger(subsystem: "pl.dmq.peering", category: "stored-values")

/// One Codable value kept as JSON under one `UserDefaults` key.
///
/// A write over a value this build cannot read first copies it to `<key>.unreadable`: one copy per key, the newest unreadable value wins.
public struct DefaultsSlot<Value: Codable> {
    /// How the JSON sits under the key. A key keeps the form its first build wrote: an older build cannot read the other.
    public enum Form: Sendable {
        case jsonData
        /// For a key a view also reads through `@AppStorage` as a `String`. Empty text is nothing stored.
        case jsonText
    }

    public enum Loaded {
        case nothing
        case value(Value)
        case unreadable(UnreadableStoredValue)

        public var value: Value? {
            if case .value(let value) = self { return value }
            return nil
        }
    }

    private let key: String
    private let defaults: UserDefaults
    private let form: Form

    public init(key: String, defaults: UserDefaults = .standard, storedAs form: Form = .jsonData) {
        self.key = key
        self.defaults = defaults
        self.form = form
    }

    private var unreadableKey: String { key + ".unreadable" }

    public func load() -> Loaded {
        guard let stored = defaults.object(forKey: key) else { return .nothing }
        let data: Data
        switch form {
        case .jsonData:
            guard let bytes = stored as? Data else { return unreadable(byteCount: 0, reason: .notData) }
            data = bytes
        case .jsonText:
            guard let text = stored as? String else { return unreadable(byteCount: 0, reason: .notText) }
            if text.isEmpty { return .nothing }
            data = Data(text.utf8)
        }
        do {
            return .value(try JSONDecoder().decode(Value.self, from: data))
        } catch {
            return unreadable(byteCount: data.count, reason: .init(error))
        }
    }

    private func unreadable(byteCount: Int, reason: UnreadableStoredValue.Reason) -> Loaded {
        .unreadable(UnreadableStoredValue(key: key, byteCount: byteCount, reason: reason))
    }

    public func save(_ value: Value) throws {
        try write(value, over: load())
    }

    /// Changes what is stored, starting from `fallback` when nothing is stored or it cannot be read.
    @discardableResult
    public func update(from fallback: Value, _ change: (inout Value) -> Void) throws -> Value {
        let loaded = load()
        var value = loaded.value ?? fallback
        change(&value)
        try write(value, over: loaded)
        return value
    }

    /// Forgets what is stored. A value this build cannot read is kept aside first, as it is before a write.
    public func remove() {
        keepAside(load())
        defaults.removeObject(forKey: key)
    }

    /// Encodes before anything is touched, so a value that cannot be encoded leaves both keys as they were.
    private func write(_ value: Value, over loaded: Loaded) throws {
        let data = try JSONEncoder().encode(value)
        keepAside(loaded)
        switch form {
        case .jsonData: defaults.set(data, forKey: key)
        case .jsonText: defaults.set(String(decoding: data, as: UTF8.self), forKey: key)
        }
    }

    private func keepAside(_ loaded: Loaded) {
        guard case .unreadable(let unreadable) = loaded else { return }
        defaults.set(defaults.object(forKey: key), forKey: unreadableKey)
        storedValueLog.error(
            "\(unreadable.key, privacy: .public): \(unreadable.byteCount) bytes this build cannot read (\(unreadable.reason.rawValue, privacy: .public)) were kept under \(unreadableKey, privacy: .public)"
        )
    }
}

extension DefaultsSlot.Loaded: Equatable where Value: Equatable {}

/// For a store whose API cannot tell its caller that a save failed.
extension DefaultsSlot {
    func saveOrLog(_ value: Value) {
        logFailure { try save(value) }
    }

    func updateOrLog(from fallback: Value, _ change: (inout Value) -> Void) {
        logFailure { try update(from: fallback, change) }
    }

    private func logFailure(_ write: () throws -> Void) {
        do {
            try write()
        } catch {
            storedValueLog.error("\(key, privacy: .public) was not saved: \(Self.kind(of: error), privacy: .public)")
        }
    }

    /// An encoding error's own description prints the value it refused.
    private static func kind(of error: any Error) -> String {
        switch error {
        case EncodingError.invalidValue: "a value JSON cannot hold"
        default: String(describing: type(of: error))
        }
    }
}
