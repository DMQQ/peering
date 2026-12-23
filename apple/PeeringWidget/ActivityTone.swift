import SwiftUI

/// A session's state, as the colour of the dot on its tile.
///
/// The colours are copies of `ColorPalette`'s (`Peering/Design/Theme.swift`), which this target cannot link.
enum ActivityTone {
    case live
    case pending
    case lost
    /// A turn that ended well: the app's one accent blue, so it reads apart from the green of work in progress.
    case finished

    /// The whole Lock Screen card, solid so no wallpaper shows through: the app's blue at rest, the state's colour when it needs a look.
    var cardTint: Color {
        switch self {
        case .live: return Color(red: 0.06, green: 0.11, blue: 0.20)
        case .pending: return Color(red: 0.22, green: 0.15, blue: 0.04)
        case .lost: return Color(red: 0.23, green: 0.08, blue: 0.07)
        case .finished: return Color(red: 0.07, green: 0.16, blue: 0.32)
        }
    }

    var tint: Color {
        switch self {
        case .live: return .green
        case .pending: return Color(red: 0.97, green: 0.75, blue: 0.35)
        case .lost: return Color(red: 0.98, green: 0.45, blue: 0.40)
        case .finished: return Color(red: 0.40, green: 0.65, blue: 1.0)
        }
    }
}
