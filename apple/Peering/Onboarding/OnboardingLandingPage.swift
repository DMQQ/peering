import SwiftUI

/// The first thing on screen: the app at work, one promise, one way on.
struct OnboardingLandingPage: View {
    /// The clips rest while another page is up.
    let isCurrent: Bool
    var onContinue: () -> Void

    @State private var appeared = false
    @State private var reel: Int? = 0
    @State private var progress = ReelProgress()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LandingReel(isPlaying: isCurrent && scenePhase == .active, page: $reel, progress: progress)
                .ignoresSafeArea()

            LinearGradient(
                stops: [.init(color: .clear, location: 0.52), .init(color: ColorPalette.backdrop.opacity(0.8), location: 0.71), .init(color: ColorPalette.backdrop, location: 0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            // It covers the clips, which are swiped through it.
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 14) {
                ReelDots(page: $reel, progress: progress, moves: !reduceMotion)
                line(delay: 0.15) {
                    Text("Your Mac, from anywhere.")
                        .font(DisplayFont.display(44))
                        .tracking(-1.7)
                        .foregroundStyle(ColorPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                line(delay: 0.3) {
                    Text("See your screen, tap it, type on it.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                line(delay: 0.45) {
                    OnboardingButton(title: String(localized: "See how it works"), fillsWidth: true, action: onContinue)
                        .padding(.top, 14)
                }
            }
            .frame(maxWidth: 460, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
            // The whole block, not just its glyphs: a swipe between the words would otherwise turn the clips.
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .onAppear { appeared = true }
    }

    /// Each line rises a beat after the one above it.
    private func line(delay: Double, @ViewBuilder content: () -> some View) -> some View {
        content()
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 26)
            .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.7).delay(delay), value: appeared)
    }
}
