import SwiftUI

/// A Mac to connect to: its name, and the Mac itself wearing its own wallpaper.
struct MacCard: View {
    let hostID: String
    let name: String
    let detail: String
    let status: MacThumbnail.Status
    var frame = ComputerFrame.macBook
    var tag: String?
    /// The Mac was tapped while nothing could reach it and is being looked for.
    var isLookedFor = false
    /// Room kept at the foot of the card for buttons laid over it.
    var footerHeight: CGFloat = 0
    /// False for the copy that stays behind while the connecting screen takes the Mac.
    var showsMac = true
    var onMacFrame: ((CGRect) -> Void)?

    static let shortcutsHeight: CGFloat = 56

    @State private var wallpaper: CGImage?
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    var body: some View {
        VStack(spacing: 14) {
            MacThumbnail(hostID: hostID, status: status, frame: frame, displayWidth: 216, showsDot: false, onScreenFrame: onMacFrame)
                .opacity(showsMac ? 1 : 0)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(DisplayFont.display(.title))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 7) {
                        if isLookedFor {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else if status != .offline {
                            StatusDot(tint: status == .connected ? ColorPalette.accent : .green, size: 10)
                                .accessibilityLabel(String(localized: "Online"))
                        }
                        Text(detail)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(status == .connected ? ColorPalette.accent : .white.opacity(0.75))
                            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    }
                }
                Spacer(minLength: 0)
                if let tag {
                    Text(tag)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.5), in: Capsule())
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .padding(.bottom, footerHeight)
        .frame(maxWidth: .infinity)
        // Thinned, so the glass under it still shows through.
        .background { backdrop.opacity(0.6).clipShape(Self.shape) }
        .glassSurface(in: Self.shape)
        .contentShape(Self.shape)
        .task(id: WallpaperErasures.shared.taskID(for: hostID)) {
            let image = await WallpaperStore.thumbnail(hostID: hostID, maxPixels: 900)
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
