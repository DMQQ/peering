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

    var tint: Color {
        switch self {
        case .live: return .green
        case .pending: return Color(red: 0.97, green: 0.75, blue: 0.35)
        case .lost: return Color(red: 0.98, green: 0.45, blue: 0.40)
        case .finished: return Color(red: 0.40, green: 0.65, blue: 1.0)
        }
    }
}
