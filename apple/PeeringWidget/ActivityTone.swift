import SwiftUI

/// A session's state, as the colour it gives its card.
enum ActivityTone {
    case live
    case pending
    case lost
    case finished

    /// White for every state but the one that wants something, which takes the app's blue. Red is left to what ends things.
    var tint: Color { self == .pending ? WidgetStyle.stateOnDark : ActivityPaint.ink }

    /// Behind white text, where the lighter blue of ``tint`` would be unreadable.
    var fill: Color { Color(red: 0.0, green: 0.42, blue: 0.86) }
}

/// The app is dark whatever the system's appearance, and its card with it.
enum ActivityPaint {
    static let paper = WidgetStyle.backdrop
    static let ink = Color.white
    static let quietInk = ink.opacity(0.72)
    static let quietFill = ink.opacity(0.16)
    /// Behind what ends something.
    static let endFill = Color.black.opacity(0.55)
    static let endInk = WidgetStyle.danger

    /// Chips and the quoted command: neutral, so the white text on them reads.
    static let wash = ink.opacity(0.12)
}
