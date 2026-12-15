import SwiftUI

/// A page's large title, the first thing in its scroll content so it moves with the page and the bar above takes over as it leaves. With `up`, a way to the folder above sits beside it.
struct HubLargeTitle: View {
    let text: String
    var up: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let up {
                Button(action: up) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: 36, height: 36)
                        .glassSurface(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Up one folder")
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
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
            .frame(height: 118)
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
