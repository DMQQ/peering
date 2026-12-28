import Foundation

/// What a look at the device ID on disk found. `unreadable` is not `absent`: between a restart and the first unlock an iPhone's preferences file exists and cannot be opened, and the ID in it is still the one every paired Mac knows.
public enum DeviceIDRead: Sendable, Equatable {
    case value(String)
    case absent
    case unreadable
}

/// What to do about the device ID, given what the defaults answered and what the file behind them holds.
public enum DeviceIDDecision: Sendable, Equatable {
    case use(String)
    /// Known to be absent: make one and store it.
    case mint
    /// It may exist and cannot be read now. A new one would be a stranger to every paired Mac, and storing it would replace the real one, so none is made and nothing is written.
    case withhold

    /// `onDisk` is asked only when the defaults had no ID: that is the one answer a failed read also gives.
    public static func decide(stored: String?, onDisk: () -> DeviceIDRead) -> DeviceIDDecision {
        if let stored, !stored.isEmpty { return .use(stored) }
        switch onDisk() {
        case .value(let id) where !id.isEmpty: return .use(id)
        case .value, .absent: return .mint
        case .unreadable: return .withhold
        }
    }
}
