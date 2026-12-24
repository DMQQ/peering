import SwiftUI

/// A Mac to connect to: its name, and the Mac itself wearing its own wallpaper.
struct MacCard: View {
    let hostID: String
    let name: String
    let detail: String
    let status: MacThumbnail.Status
    var tag: String?

    @State private var wallpaper: CGImage?

    static let height: CGFloat = 148
    private static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    if status != .offline {
                        StatusDot(tint: status == .connected ? ColorPalette.accent : .green, size: 14)
                            .accessibilityLabel(String(localized: "Online"))
                    }
                    if let tag {
                        Text(tag)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.5), in: Capsule())
                    }
                }
                .frame(height: 24)
                Spacer(minLength: 8)
                Text(name)
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(status == .connected ? ColorPalette.accent : .white.opacity(0.75))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            MacThumbnail(hostID: hostID, status: status, displayWidth: 112, showsDot: false)
                // Low in the card, so the menu button above it has its corner.
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        // Thinned, so the glass under it still shows through.
        .background { backdrop.opacity(0.6).clipShape(Self.shape) }
        .glassSurface(in: Self.shape)
        .contentShape(Self.shape)
        .task(id: hostID) {
            let image = await WallpaperStore.thumbnail(hostID: hostID, maxPixels: 600)
            withAnimation(.easeOut(duration: 0.2)) { wallpaper = image }
        }
    }

    /// The Mac's wallpaper again, darkened behind the words; a plain fill until it has sent one.
    @ViewBuilder private var backdrop: some View {
        if let wallpaper {
            // An overlay on a clear fill, so a wide picture cannot widen the card.
            Color.clear
                .overlay {
                    Image(decorative: wallpaper, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 18, opaque: true)
                        .saturation(status == .offline ? 0 : 1)
                }
                .overlay(Color.black.opacity(status == .offline ? 0.66 : 0.48))
                .transition(.opacity)
        }
    }
}
