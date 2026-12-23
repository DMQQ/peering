import SwiftUI

/// Black, with the Mac's own wallpaper coming through on the side the words do not reach.
struct ActivityBackdrop: View {
    let hostID: String?

    var body: some View {
        Color.black
            .overlay {
                if let hostID, let wallpaper = WidgetWallpaper.image(hostID: hostID) {
                    Image(decorative: wallpaper, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .opacity(0.5)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing))
                }
            }
            .clipped()
    }
}
