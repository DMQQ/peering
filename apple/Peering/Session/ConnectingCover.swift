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
    /// Set by the session's screen while its own connecting sequence is up over the picture.
    var showsSessionSequence = false
    /// Set by the session's screen while its reconnecting card is drawn. A reconnect too brief to show the card never sets it, so a blip leaves the keyboard where it is.
    var showsReconnectingCard = false

    /// A cover is drawn over the session, so nothing may be typed into it and no keyboard raised: one opened by a field the Mac reported hid the Reconnecting screen's Disconnect.
    var holdsKeyboard: Bool { isShown || showsSessionSequence || showsReconnectingCard }
}
