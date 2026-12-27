/// The folder one browser screen is on. Each presented browser holds its own, so a browser opened above another moves only itself, and what a screen starts (an upload, a new folder, the choice of a working folder) goes to ``folder``, never to wherever the Mac's browser was last left.
public struct BrowsedFolder: Equatable, Sendable {
    /// The folder on screen, which is also where this screen's actions go. Nil while it waits for the Mac to name its home folder.
    public private(set) var folder: String?
    private var remembered: String?

    public init() {}

    /// The folder brought back from memory while the screen is still on it. It may be gone since, so failing to read it is answered by ``fallBackToHome()`` and not by an error.
    public var restoredFolder: String? {
        folder == remembered ? remembered : nil
    }

    /// Where a screen starts: the folder asked for, else where the Mac's browser was last left, else the one remembered for this Mac. Only the first call decides, so a reconnect does not move a screen the person has taken somewhere.
    public mutating func settle(asked: String?, lastLeft: String?, remembered: String?) {
        guard folder == nil else { return }
        if let start = asked ?? lastLeft {
            folder = start
        } else {
            folder = remembered
            self.remembered = remembered
        }
    }

    public mutating func open(_ target: String) {
        folder = target
        remembered = nil
    }

    /// The Mac's answer to a screen that named no folder. Ignored by a screen already on one: the last-left folder it arrives through also changes whenever another browser moves.
    public mutating func adopt(home: String?) {
        if folder == nil { folder = home }
    }

    public mutating func fallBackToHome() {
        folder = nil
        remembered = nil
    }
}
