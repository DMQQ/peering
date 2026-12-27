import Foundation

/// The brightness each display had before privacy mode dimmed it, kept so a launch after a crash still knows what it owes back.
public struct SavedBrightnessStorage {
    public struct Entry: Codable, Equatable, Sendable {
        public let displayID: UInt32
        public let value: Float

        public init(displayID: UInt32, value: Float) {
            self.displayID = displayID
            self.value = value
        }
    }

    public static let key = "Peering.privacyMode.savedBrightness"

    private let slot: DefaultsSlot<[Entry]>

    public init(defaults: UserDefaults = .standard) {
        slot = DefaultsSlot(key: Self.key, defaults: defaults)
    }

    public func load() -> DefaultsSlot<[Entry]>.Loaded {
        slot.load()
    }

    /// Nothing owed is nothing stored. Either way a value this build cannot read is kept aside before it goes.
    public func save(_ entries: [Entry]) {
        if entries.isEmpty {
            slot.remove()
        } else {
            slot.saveOrLog(entries)
        }
    }
}
