import SwiftUI

/// A page's large title, the first thing in its scroll content so it moves with the page and the bar above takes over as it leaves. With `up`, a way to the folder above sits beside it.
struct HubLargeTitle: View {
    /// The folder above, named for the accessibility label, and what going there does.
    struct Up {
        let title: String
        let action: () -> Void
    }

    let text: String
    var up: Up?

    var body: some View {
        HStack(spacing: 12) {
            if let up {
                Button(action: up.action) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: 36, height: 36)
                        .glassSurface(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to \(up.title)")
            }
            Text(verbatim: text)
                .font(DisplayFont.display(34))
                .tracking(-0.8)
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}

/// What the bar over a hub page shows once the large title has scrolled under it: a blur that fades in from nothing, and the title at inline size.
struct HubBarBackdrop: View {
    /// How far the page has scrolled, in points.
    let offset: CGFloat

    var body: some View {
        // The bottom edge's recipe turned over. The material's dark variant is pinned: left to the environment it rendered light grey.
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .opacity(0.9)
            LinearGradient(colors: [ColorPalette.backdrop.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
        }
        // Sized before it is masked: the other way round the fade ran over the whole screen and the blur ended in a hard edge at 118 points. Flattened first, since a material does not take a mask on its own.
        .frame(height: 118)
        .compositingGroup()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .opacity(HubBarBackdrop.blur(forOffset: offset))
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    /// Nothing at rest, so the page's colour runs straight up to the notch, then in over the first few points of scrolling.
    static func blur(forOffset offset: CGFloat) -> Double {
        Double(min(1, max(0, (offset - 4) / 24)))
    }

    /// The inline title arrives after the large one has gone, not before.
    static func inlineTitle(forOffset offset: CGFloat) -> Double {
        Double(min(1, max(0, (offset - 34) / 18)))
    }
}
