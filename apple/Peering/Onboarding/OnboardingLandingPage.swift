import SwiftUI

/// The first thing on screen: one photograph edge to edge, one promise, one way on.
struct OnboardingLandingPage: View {
    var onContinue: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .overlay {
                    Image("OnboardingLanding")
                        .resizable()
                        .scaledToFill()
                        // A slow push in, so the still picture is alive while it is read.
                        .scaleEffect(appeared && !reduceMotion ? 1.14 : 1)
                        .animation(.easeOut(duration: 9), value: appeared)
                }
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)

            LinearGradient(
                stops: [.init(color: .clear, location: 0.35), .init(color: ColorPalette.backdrop.opacity(0.75), location: 0.7), .init(color: ColorPalette.backdrop, location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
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
                    OnboardingButton(title: String(localized: "See how it works"), action: onContinue)
                        .padding(.top, 14)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: 460, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
        // A swipe goes on as the button does: every other step of the tour is swiped.
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
            if drag.translation.width < -60 { onContinue() }
        })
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
