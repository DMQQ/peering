import CoreGraphics

/// What the connecting screen is doing, as the session logic needs to know it.
struct ConnectingCover: Equatable {
    /// Set by the root view while the connecting screen is up: a field the Mac reported focused opened the keyboard over it.
    var isShown = false
    /// The tapped Mac card, in global coordinates, for the screen to open out of.
    var origin: CGRect?
    /// The little screen inside that card, which travels to the middle.
    var macOrigin: CGRect?
    /// A session iOS closed while the app was away is being put back, told with the connecting screen, not the drop card.
    var isReturningFromBackground = false
}
