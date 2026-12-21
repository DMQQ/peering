import PeeringKit
import SwiftUI

/// The first run: four photographs, one idea each, ending at the Mac download. ``onFinish`` is called by Get started and by Skip alike.
struct OnboardingFlow: View {
    var onFinish: () -> Void

    @State private var index = 0
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let steps = OnboardingStep.all

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(steps) { step in
                    OnboardingPhotoPage(step: step, isCurrent: step.id == index)
                        .tag(step.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            controls
        }
        // The photographs carry the colour; the type over them is white whatever the phone is set to.
        .preferredColorScheme(.dark)
        .onChange(of: index, initial: true) { _, page in Analytics.onboardingPage(page) }
    }

    private var isLast: Bool { index == steps.count - 1 }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                progress
                skip
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            Spacer(minLength: 0)
            WelcomePrimaryButton(
                title: isLast ? String(localized: "Get started") : String(localized: "Next"),
                action: advance
            )
            .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
            .padding(.horizontal, horizontalSizeClass == .regular ? 48 : 22)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: horizontalSizeClass == .regular ? .leading : .center)
        }
    }

    /// One bar a step, filled as far as the story has got.
    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(steps) { step in
                Capsule()
                    .fill(.white.opacity(step.id <= index ? 0.95 : 0.28))
                    .frame(height: 3)
            }
        }
        .animation(Motion.settle, value: index)
        .accessibilityHidden(true)
    }

    private var skip: some View {
        Button("Skip", action: onFinish)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .glassSurface(in: Capsule(), interactive: true)
            .buttonStyle(RailButtonStyle(scale: 0.96))
    }

    private func advance() {
        guard !isLast else {
            Analytics.onboardingCompleted()
            onFinish()
            return
        }
        withAnimation(Motion.arrive) { index += 1 }
    }
}

#if DEBUG
#Preview {
    OnboardingFlow(onFinish: {})
}
#endif
