import SwiftUI

/// A session's state, as the colour it gives its card.
enum ActivityTone {
    case live
    case pending
    case lost
    case finished

    /// Glyphs, text, dots and the island's outline. The app's one state blue for anything going well, red for a failure.
    var tint: Color { self == .lost ? WidgetStyle.danger : WidgetStyle.stateOnDark }

    /// Behind white text, where the lighter blue of ``tint`` would be unreadable.
    var fill: Color { self == .lost ? Color(red: 0.78, green: 0.22, blue: 0.20) : Color(red: 0.0, green: 0.42, blue: 0.86) }
}

/// The app is dark whatever the system's appearance, and its card with it.
enum ActivityPaint {
    static let paper = WidgetStyle.backdrop
    static let ink = Color.white
    static let quietInk = ink.opacity(0.72)
    static let quietFill = ink.opacity(0.16)
    /// Behind what ends something.
    static let endFill = ink.opacity(0.16)
    static let endInk = WidgetStyle.danger

    /// Chips and the quoted command: neutral, so the white text on them reads.
    static let wash = ink.opacity(0.12)
}
