import PeeringKit
import SwiftUI

/// The first run: a landing screen, the tour, and the paywall for anyone who has to buy. ``onFinish`` is called once, at the end.
struct OnboardingFlow: View {
    var onFinish: () -> Void

    /// The landing is the page before the first step.
    private static let landingPage = -1

    @State private var page: Int? = landingPage
    @State private var reachedPaywall = false
    @Environment(StoreManager.self) private var store

    private let steps = OnboardingStep.all

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()

            tour
        }
        // White type on the dark backdrop whatever the phone is set to.
        .preferredColorScheme(.dark)
        .task { await store.start() }
        .onChange(of: page, initial: true) { _, page in Analytics.onboardingPage(max(page ?? 0, 0)) }
        .onChange(of: isOnPaywall) { _, isOn in if isOn { reachedPaywall = true } }
    }

    private var index: Int { page ?? Self.landingPage }
    private var isOnLanding: Bool { index == Self.landingPage }

    /// Anyone known to owe gets the paywall as one more page. Not while the store has not answered: counted as owing, a store that never answered left a subscriber on a page with no way past it. The dial asks again.
    private var owesPaywall: Bool {
#if DEBUG
        true
#else
        store.entitlement.paywall(at: .tourEnd) != nil
#endif
    }

    private var pages: TourPages {
        TourPages(steps: steps.count, owesPaywall: owesPaywall, reachedPaywall: reachedPaywall, hasBought: store.entitlement.provenPlan != nil)
    }
    private var isOnPaywall: Bool { pages.isPaywall(index) }
    private var isLast: Bool { pages.isLast(index) }

    /// The button floats over the pager, so that the pages keep their size when it gives way to the paywall's own.
    private static let buttonRoom: CGFloat = 82

    private var tour: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    OnboardingLandingPage(isCurrent: isOnLanding, onContinue: advance)
                        .containerRelativeFrame(.horizontal)
                        .id(Self.landingPage)
                    ForEach(steps) { step in
                        OnboardingPhotoPage(step: step, isCurrent: step.id == index)
                            .padding(.bottom, Self.buttonRoom)
                            .containerRelativeFrame(.horizontal)
                            .id(step.id)
                    }
                    if pages.endsOnPaywall {
                        paywallPage
                            .containerRelativeFrame(.horizontal)
                            .id(steps.count)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            if !isOnPaywall, !isOnLanding {
                OnboardingButton(title: isLast ? String(localized: "Get started") : String(localized: "Next"), action: advance)
                    .padding(.bottom, 18)
                    .transition(.opacity)
            }
        }
        .animation(Motion.tap, value: index)
        .overlay(alignment: .top) {
            progress
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .opacity(isOnLanding ? 0 : 1)
                .animation(Motion.tap, value: isOnLanding)
        }
    }

    /// One bar a step, filled as far as the story has got.
    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(0..<pages.count, id: \.self) { number in
                Capsule()
                    .fill(.white.opacity(number <= index ? 0.95 : 0.35))
                    .frame(height: 3)
            }
        }
        // Over the photograph now, which may be any brightness.
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        .animation(Motion.settle, value: index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(index + 1) of \(pages.count)"))
        .accessibilityHidden(isOnLanding)
    }

    private var paywallPage: some View {
        PaywallView(reason: .trial, onDismiss: finish, isTourPage: true, isShown: isOnPaywall)
#if DEBUG
            // A phone from before the paywall owes nothing, so this is the way out without buying.
            .overlay(alignment: .topTrailing) {
                Button { finish() } label: { Text(verbatim: "Skip (debug)") }
                    .buttonStyle(.bordered)
                    .padding(.top, 76)
                    .padding(.trailing, 12)
            }
#endif
    }

    private func advance() {
        guard !isLast else { return finish() }
        withAnimation(Motion.arrive) { page = index + 1 }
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
