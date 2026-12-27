import Foundation
import os

private let storedValueLog = Logger(subsystem: "pl.dmq.peering", category: "stored-values")

/// One Codable value kept as JSON under one `UserDefaults` key.
///
/// A write over a value this build cannot read first copies it to `<key>.unreadable`: one copy per key, the newest unreadable value wins.
public struct DefaultsSlot<Value: Codable> {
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

    public init(key: String, defaults: UserDefaults = .standard) {
        self.key = key
        self.defaults = defaults
    }

    private var unreadableKey: String { key + ".unreadable" }

    public func load() -> Loaded {
        guard let stored = defaults.object(forKey: key) else { return .nothing }
        guard let data = stored as? Data else {
            return .unreadable(UnreadableStoredValue(key: key, byteCount: 0, reason: .notData))
        }
        do {
            return .value(try JSONDecoder().decode(Value.self, from: data))
        } catch {
            return .unreadable(UnreadableStoredValue(key: key, byteCount: data.count, reason: .init(error)))
        }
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

    /// Encodes before anything is touched, so a value that cannot be encoded leaves both keys as they were.
    private func write(_ value: Value, over loaded: Loaded) throws {
        let data = try JSONEncoder().encode(value)
        if case .unreadable(let unreadable) = loaded {
            defaults.set(defaults.object(forKey: key), forKey: unreadableKey)
            storedValueLog.error(
                "\(unreadable.key, privacy: .public): \(unreadable.byteCount) bytes this build cannot read (\(unreadable.reason.rawValue, privacy: .public)) were kept under \(unreadableKey, privacy: .public)"
            )
        }
        defaults.set(data, forKey: key)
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
