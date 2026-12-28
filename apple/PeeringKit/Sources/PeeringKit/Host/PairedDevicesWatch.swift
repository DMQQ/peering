import RemoteCore

/// What the Mac's window says about a store of paired phones it cannot read, kept up from what the store answers.
public struct PairedDevicesWatch: Sendable, Equatable {
    public enum Card: Sendable, Equatable {
        /// The Keychain would not answer. Nothing is erased, and the card leaves once the store reads again.
        case keychainUnavailable
        /// Neither stored copy decodes, so only deleting them lets a phone pair again.
        case corrupt

        init(_ unreadable: PinStore.Unreadable) {
            switch unreadable {
            case .keychainUnavailable: self = .keychainUnavailable
            case .corrupt: self = .corrupt
            }
        }

        public var offersReset: Bool { self == .corrupt }

        /// Whether asking the store again can take the card down. Damaged bytes stay damaged until they are reset.
        public var clearsItself: Bool { self == .keychainUnavailable }
    }

    /// `nil` while the store reads, which is when the window says nothing about it.
    public private(set) var card: Card?
    private var alarmCounted = false

    public init() {}

    /// - Returns: whether the list of phones has to be read again, because it was taken while the store could not say who is paired.
    public mutating func storeSays(_ unreadable: PinStore.Unreadable?) -> Bool {
        let couldNotSay = card != nil
        card = unreadable.map(Card.init)
        return couldNotSay && card == nil
    }

    /// - Returns: whether to count this alarm. Once per launch: each start of the server makes a new store, and an unreadable one raises it again.
    public mutating func alarmRaised() -> Bool {
        defer { alarmCounted = true }
        return !alarmCounted
    }
}
