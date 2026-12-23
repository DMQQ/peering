import PeeringKit
import SwiftUI

/// The first run: a landing screen, the tour, and the paywall for anyone who has to buy. ``onFinish`` is called once, at the end.
struct OnboardingFlow: View {
    var onFinish: () -> Void

    private enum Stage { case landing, tour, paywall }

    @State private var stage = Stage.landing
    @State private var page: Int? = 0
    @Environment(StoreManager.self) private var store

    private let steps = OnboardingStep.all

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()

            switch stage {
            case .landing:
                OnboardingLandingPage { move(to: .tour) }
                    .transition(.opacity.combined(with: .scale(scale: 1.06)))
            case .tour:
                tour.transition(.opacity.combined(with: .move(edge: .trailing)))
            case .paywall:
                PaywallView(reason: .trial, onDismiss: finish)
#if DEBUG
                    // A phone from before the paywall owes nothing, so this is the way out without buying.
                    .overlay(alignment: .topTrailing) {
                        Button { finish() } label: { Text(verbatim: "Skip (debug)") }
                            .buttonStyle(.bordered)
                            .padding(12)
                    }
#endif
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // White type on the dark backdrop whatever the phone is set to.
        .preferredColorScheme(.dark)
        .task { await store.start() }
        .onChange(of: page, initial: true) { _, page in Analytics.onboardingPage(page ?? 0) }
    }

    private var index: Int { page ?? 0 }
    private var isLast: Bool { index == steps.count - 1 }

    private var tour: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(steps) { step in
                        OnboardingPhotoPage(step: step, isCurrent: step.id == index)
                            .containerRelativeFrame(.horizontal)
                            .id(step.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)

            OnboardingButton(title: isLast ? String(localized: "Get started") : String(localized: "Next"), action: advance)
                .padding(.top, 8)
                .padding(.bottom, 18)
        }
        .overlay(alignment: .top) {
            progress
                .padding(.horizontal, 22)
                .padding(.top, 10)
        }
    }

    /// One bar a step, filled as far as the story has got.
    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(steps) { step in
                Capsule()
                    .fill(.white.opacity(step.id <= index ? 0.95 : 0.35))
                    .frame(height: 3)
            }
        }
        // Over the photograph now, which may be any brightness.
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        .animation(Motion.settle, value: index)
        .accessibilityHidden(true)
    }

    private func move(to next: Stage) {
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.55)) { stage = next }
    }

    private func advance() {
        guard isLast else {
            withAnimation(Motion.arrive) { page = index + 1 }
            return
        }
#if DEBUG
        move(to: .paywall)
#else
        // Not yet known counts as owing: the paywall lets a subscriber through as soon as the store answers.
        if store.requiresPurchase || store.access == .unknown {
            move(to: .paywall)
        } else {
            finish()
        }
#endif
    }

    private func finish() {
        Analytics.onboardingCompleted()
        onFinish()
    }
}

#if DEBUG
#Preview {
    OnboardingFlow(onFinish: {})
        .previewEnvironment()
}
#endif
