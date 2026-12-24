import SwiftUI

/// A photograph over most of the screen, and under it the words on plain dark, so no picture has to be quiet enough to read type over.
struct OnboardingPhotoPage: View {
    let step: OnboardingStep
    /// The words arrive each time the page does.
    let isCurrent: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private static let wordsHeight: CGFloat = 196

    /// The same on every page, so every picture is the same size; the download card needs more room than words do.
    private var copyHeight: CGFloat { step.offersMacDownload ? 360 : Self.wordsHeight }

    var body: some View {
        VStack(spacing: 18) {
            photo
            // Scrolls only where a language or a large text size does not fit the fixed block.
            ScrollView(.vertical, showsIndicators: false) {
                copy
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: copyHeight)
            .frame(maxWidth: horizontalSizeClass == .regular ? 560 : .infinity)
            .padding(.horizontal, 22)
        }
    }

    private var photo: some View {
        let moves = !reduceMotion
        return GeometryReader { card in
            Image(step.photo)
                .resizable()
                .accessibilityHidden(true)
                .scaledToFill()
                .frame(width: card.size.width, height: card.size.height)
                .overlay {
                    if moves, let url = step.clip.flatMap({ Bundle.main.url(forResource: $0, withExtension: "mp4") }) {
                        StepClip(url: url, isPlaying: isCurrent && scenePhase == .active)
                    }
                }
                .pageLag(isOn: moves)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous))
        }
        // The tiles say again what the words below already do, and take no touch from the play button under them.
        .overlay { OnboardingChips(chips: step.chips, isShown: isCurrent, moves: moves).accessibilityHidden(true).allowsHitTesting(false) }
        .pageTurn(isOn: moves)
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
