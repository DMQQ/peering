/// The relay key as this run of the app knows it, so the keychain is asked once and not on every dial.
///
/// A read that failed is never remembered as "no key": a locked phone refuses the read, and the first one after the unlock has to reach the keychain.
public struct RelayKeyMemory: Sendable {
    private var key: String?
    private var failureIsLogged = false

    public init() {}

    /// The key the keychain is known to hold. Nil means it has to be asked.
    public var known: String? { key }

    /// The keychain returned `key`, or took it as a new item.
    public mutating func keychainHolds(_ key: String) {
        self.key = key
        failureIsLogged = false
    }

    /// The keychain refused a read. True when this failure is worth a log line: the first since the keychain last answered.
    public mutating func readFailed() -> Bool {
        defer { failureIsLogged = true }
        return !failureIsLogged
    }
}
