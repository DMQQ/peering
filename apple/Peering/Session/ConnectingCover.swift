import CoreGraphics

/// What the connecting screen is doing, as the session logic needs to know it.
struct ConnectingCover: Equatable {
    /// Set by the root view while the connecting screen or the relaunch cover is up: a field the Mac reported focused opened the keyboard over it.
    var isShown = false
    /// Set by the root view while the cover a relaunch opens on is up. It tells a reconnect, where the list's connecting screen tells a connection, and the session under it has to match.
    var isRelaunchCover = false
    /// The tapped Mac card, in global coordinates, for the screen to open out of.
    var origin: CGRect?
    /// The little screen inside that card, which travels to the middle.
    var macOrigin: CGRect?
    /// A session iOS closed while the app was away is being put back: a reconnect with nothing lost in front of the person. Cleared by the session's screen once the return is over.
    var isReturningFromBackground = false
}
