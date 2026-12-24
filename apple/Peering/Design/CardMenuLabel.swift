import SwiftUI

/// The "more" button at the corner of a Mac's or a server's card.
struct CardMenuLabel: View {
    var body: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ColorPalette.ink)
            .frame(width: 44, height: 44)
            .glassSurface(in: Circle(), interactive: true)
    }
}
