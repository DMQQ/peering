import SwiftUI

/// A paired Mac as a small MacBook showing its own wallpaper, with its reachability as a glassy dot on the corner.
/// A Mac that has not sent a wallpaper yet shows an empty dark screen in the same frame.
struct MacThumbnail: View {
    let hostID: String
    /// Nil hides the dot: the caller has nothing to say about the Mac's state.
    var status: Color?
    @State private var wallpaper: CGImage?

    var body: some View {
        MacDrawing(displayHeight: 30) {
            if let wallpaper {
                Image(decorative: wallpaper, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                LinearGradient(colors: [.white.opacity(0.1), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom)
            }
        }
        .frame(width: 56, height: 40)
        .overlay(alignment: .topTrailing) {
            if let status {
                StatusDot(tint: status, size: 10)
                    .offset(x: 3, y: -3)
            }
        }
        .task(id: hostID) {
            let image = await WallpaperStore.thumbnail(hostID: hostID)
            withAnimation(.easeOut(duration: 0.2)) { wallpaper = image }
        }
        .accessibilityHidden(true)
    }
}
