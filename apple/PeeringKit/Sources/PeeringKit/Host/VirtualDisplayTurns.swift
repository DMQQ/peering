/// Whose turn it is to change the displays made for phones, and whether one that took seconds to come is still wanted when it is there.
///
/// One change at a time: a limit checked, or a display picked to show instead, has to hold until the change is done.
public struct VirtualDisplayTurns: Sendable {
    /// Names one making, so that phones leaving during it are told apart from phones that left before.
    public struct Making: Sendable, Equatable {
        fileprivate let session: UInt64
    }

    private var session: UInt64 = 0
    private var isChanging = false
    public private(set) var isQuitting = false

    public init() {}

    public var mayChange: Bool { !isChanging && !isQuitting }

    /// Nil while something else is changing, and for good once the app quits.
    public mutating func beginMaking() -> Making? {
        guard mayChange else { return nil }
        isChanging = true
        return Making(session: session)
    }

    public mutating func beginRemoving() -> Bool {
        guard mayChange else { return false }
        isChanging = true
        return true
    }

    public mutating func end() {
        isChanging = false
    }

    /// Everything made for them goes, and what is still being made with it.
    public mutating func phonesLeft() {
        session &+= 1
    }

    public mutating func quit() {
        isQuitting = true
        session &+= 1
    }

    public func isWanted(_ making: Making) -> Bool {
        making.session == session
    }
}
