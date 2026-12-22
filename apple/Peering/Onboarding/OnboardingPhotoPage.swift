import SwiftUI

/// A photograph over most of the screen, and under it the words on plain dark, so no picture has to be quiet enough to read type over.
struct OnboardingPhotoPage: View {
    let step: OnboardingStep
    /// The words arrive each time the page does.
    let isCurrent: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// The same on every page, so every picture is the same size.
    private static let copyHeight: CGFloat = 250

    var body: some View {
        VStack(spacing: 18) {
            photo
            // Scrolls only where a language or a large text size does not fit the fixed block.
            ScrollView(.vertical, showsIndicators: false) {
                copy
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: Self.copyHeight)
            .frame(maxWidth: horizontalSizeClass == .regular ? 560 : .infinity)
            .padding(.horizontal, 22)
        }
    }

    private var photo: some View {
        let moves = !reduceMotion
        return GeometryReader { card in
            Image(step.photo)
                .resizable()
                .scaledToFill()
                .frame(width: card.size.width, height: card.size.height)
                // The picture lags behind its frame as the page travels.
                .visualEffect { content, proxy in
                    let travel = moves ? proxy.frame(in: .scrollView(axis: .horizontal)).minX : 0
                    return content
                        .scaleEffect(1 + min(abs(travel) / max(proxy.size.width, 1), 1) * 0.25)
                        .offset(x: -travel * 0.6)
                }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous))
        }
        // The whole card turns and draws back as it leaves, so the change is seen whatever the picture is of.
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            let turn = moves ? phase.value : 0
            return content
                .scaleEffect(1 - abs(turn) * 0.18)
                .rotation3DEffect(.degrees(turn * -30), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .opacity(1 - abs(turn) * 0.5)
        }
        .accessibilityHidden(true)
    }

    private var copy: some View {
        let moves = !reduceMotion
        return VStack(alignment: .leading, spacing: 10) {
            StreamingText(text: step.title, isActive: isCurrent)
                .font(DisplayFont.display(32))
                .tracking(-1.1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            // The words after the title, once it is mostly written.
            if step.offersMacDownload {
                OnboardingMacSteps(whyDownload: step.body)
                    .opacity(isCurrent ? 1 : 0)
                    .animation(.easeOut(duration: 0.4).delay(0.4), value: isCurrent)
            } else {
                StreamingText(text: step.body, isActive: isCurrent, delay: .milliseconds(450))
                    .font(.body)
                    .opacity(0.72)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The words run ahead of the page and fade, so picture, frame and text move at three speeds.
        .visualEffect { content, proxy in
            let travel = moves ? proxy.frame(in: .global).minX - 22 : 0
            return content
                .offset(x: travel * 0.45)
                .opacity(1 - min(abs(travel) / max(proxy.size.width, 1) * 1.6, 1))
        }
    }
}
