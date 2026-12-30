import SwiftUI

/// The connected Mac as a round avatar: its wallpaper behind, a small drawn Mac in front showing the same wallpaper sharp, and the connection's state as a dot on the rim.
struct MacAvatar: View {
    let wallpaper: WallpaperStore.Prepared?
    let stateTint: Color
    @Environment(\.computerFrame) private var frame
    var size: CGFloat = 46
    /// Nil is a circle. Landscape sets the rail's corner less the margin around the avatar, so it sits concentric in the capsule.
    var cornerRadius: CGFloat?

    var body: some View {
        ZStack {
            backdrop
            ComputerPicture(frame: frame, displayWidth: size * 0.3 * MacStageMetrics.aspect) {
                if let wallpaper {
                    Image(decorative: wallpaper.sharp, scale: 1).resizable().scaledToFill()
                } else {
                    Color.white.opacity(0.14)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 1))
        .overlay(alignment: .bottomTrailing) {
            StatusDot(tint: stateTint, size: 11)
                .padding(2)
                .background(.black.opacity(0.7), in: Circle())
                .offset(x: 2, y: 2)
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius ?? size / 2, style: .continuous)
    }

    @ViewBuilder
    private var backdrop: some View {
        if let wallpaper {
            // Inside a clear overlay so the filled image takes the circle's size instead of setting it.
            Color.clear
                .overlay { Image(decorative: wallpaper.blurred, scale: 1).resizable().scaledToFill() }
                .overlay(Color.black.opacity(0.3))
                .clipped()
        } else {
            LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom)
        }
    }
}
