import SwiftUI

/// A photograph filling the screen, a dark foot under it for the words to sit on, and the words.
struct OnboardingPhotoPage: View {
    let step: OnboardingStep
    let isCurrent: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// How far the photograph drifts in while its screen is the one showing.
    private static let drift: CGFloat = 1.06

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            photo
            scrim
            copy
        }
        .ignoresSafeArea()
    }

    private var photo: some View {
        GeometryReader { proxy in
            Image(step.photo)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(isCurrent && !reduceMotion ? Self.drift : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 9), value: isCurrent)
                .clipped()
        }
        .accessibilityHidden(true)
    }

    /// Dark enough at the foot for white type over any photograph, clear above the middle so the picture is the first thing seen.
    private var scrim: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0.30),
                .init(color: .black.opacity(0.62), location: 0.62),
                .init(color: .black.opacity(0.92), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(step.title)
                .font(DisplayFont.display(40))
                .tracking(-1.4)
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(step.body)
                .font(.body)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            if step.offersMacDownload { MacDownloadRow() }
        }
        .frame(maxWidth: horizontalSizeClass == .regular ? 560 : .infinity, alignment: .leading)
        .padding(.horizontal, horizontalSizeClass == .regular ? 48 : 22)
        // Clear of the progress bar and button the flow draws over every page.
        .padding(.bottom, Self.controlsHeight)
    }

    static let controlsHeight: CGFloat = 112
}
