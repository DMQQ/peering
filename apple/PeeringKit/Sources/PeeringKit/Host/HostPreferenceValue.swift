import Foundation

/// A value the Mac host keeps under one key as a plain property-list value, not as JSON: a view reads some of these keys through `@AppStorage`, and an installed host already holds them in this form.
public protocol HostPreferenceValue {
    /// Asked only when something is stored under the key. Nil when it is not this type.
    static func stored(under key: String, in defaults: UserDefaults) -> Self?
    /// Nil removes the key.
    var storedForm: Any? { get }
}

extension HostPreferenceValue {
    public var storedForm: Any? { self }
}

/// A value `UserDefaults` holds as itself, so a dictionary of them casts.
public protocol PropertyListScalar {}
extension String: PropertyListScalar {}
extension Int: PropertyListScalar {}

extension Bool: HostPreferenceValue {
    /// As the system reads a switch, so one written by hand as text or a number keeps reading as it did.
    public static func stored(under key: String, in defaults: UserDefaults) -> Bool? {
        defaults.bool(forKey: key)
    }
}

extension Int: HostPreferenceValue {
    public static func stored(under key: String, in defaults: UserDefaults) -> Int? {
        defaults.object(forKey: key) as? Int
    }
}

extension String: HostPreferenceValue {
    public static func stored(under key: String, in defaults: UserDefaults) -> String? {
        defaults.string(forKey: key)
    }
}

extension Date: HostPreferenceValue {
    public static func stored(under key: String, in defaults: UserDefaults) -> Date? {
        defaults.object(forKey: key) as? Date
    }
}

extension Data: HostPreferenceValue {
    public static func stored(under key: String, in defaults: UserDefaults) -> Data? {
        defaults.data(forKey: key)
    }
}

extension Array: HostPreferenceValue where Element == String {
    public static func stored(under key: String, in defaults: UserDefaults) -> [String]? {
        defaults.stringArray(forKey: key)
    }
}

extension Dictionary: HostPreferenceValue where Key == String, Value: PropertyListScalar {
    public static func stored(under key: String, in defaults: UserDefaults) -> [String: Value]? {
        defaults.dictionary(forKey: key) as? [String: Value]
    }
}

extension Optional: HostPreferenceValue where Wrapped: HostPreferenceValue {
    public static func stored(under key: String, in defaults: UserDefaults) -> Wrapped?? {
        Wrapped.stored(under: key, in: defaults).map(Optional.some)
    }

    public var storedForm: Any? {
        flatMap(\.storedForm)
    }
}

extension HostPreferenceValue where Self: RawRepresentable, RawValue == String {
    /// A case this build does not know is not this type: it stays stored and the default is used.
    public static func stored(under key: String, in defaults: UserDefaults) -> Self? {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:))
    }

    public var storedForm: Any? { rawValue }
}
