import PeeringKit
import StoreKit
import SwiftUI
import UIKit

struct OnboardingView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(StoreManager.self) var store

    @State var index = 0
    @State var stageHeight: CGFloat = 0
    @State var tallestWords: CGFloat = 0
    @State var contentVisible = false
    @State var chosen: PlanOffer? = .subscription

    @State var addressCopied = false

    @State var restoreNote: String?

    static var freeLine: String {
        let line = String(localized: "\(RelayPlan.free.allowanceSpelling) a day away from your own network")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    static let bodyHeight: CGFloat = 124

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                regularWidthBody
            } else {
                compactWidthBody
            }
        }
        .onAppear(perform: revealContent)
        .onChange(of: index, initial: true) { _, page in Analytics.onboardingPage(page) }
    }

    var compactWidthBody: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()
            TopGlow()

            VStack(spacing: 0) {
                TabView(selection: $index) {
                    ForEach(Array(Self.pages.enumerated()), id: \.offset) { offset, page in
                        pageView(page, at: offset).tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .background { wordsRuler }
                // Inside the pages so it keeps the swipe area: beside them, the frame would take the top two thirds of the screen out of the gesture.
                .overlay(alignment: .top) { stage }

                indicator
                actions
            }

            if !showsPlans, !isLast {
                SkipButton(action: skip)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    @ViewBuilder
    func pageView(_ page: Page, at offset: Int) -> some View {
        let here = offset == index
        let shown = here ? contentVisible : true

        if case .plans = page.content {
            plansPage(page, shown: shown, lit: here)
        } else {
            devicePage(page, shown: shown, lit: here)
        }
    }

    func plansPage(_ page: Page, shown: Bool, lit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(page.title, lit: lit)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 14)
                .animation(motion(delay: 0.09), value: shown)

            PlansHero()
                .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .opacity(shown ? 1 : 0)
                .animation(motion(delay: 0.16), value: shown)

            plans

            legalLinks
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    /// **Nothing is bought here and the links are here anyway:** the page shows prices, which is enough to look like a sales screen to App Review.
    var legalLinks: some View {
        VStack(spacing: 6) {
            HStack(spacing: 18) {
                // App Review looks for restore on any screen that shows subscription prices.
                Button(store.isPurchasing ? "Restoring…" : "Restore purchases") {
                    restoreNote = nil
                    Task {
                        let restored = await store.restore()
                        restoreNote = PurchaseRestoreFeedback.message(
                            didRestore: restored,
                            error: store.purchaseError
                        )
                    }
                }
                .disabled(store.isPurchasing)
                Link("Privacy Policy", destination: Legal.privacy)
                Link("Terms of Use", destination: Legal.terms)
            }

            if let note = restoreNote {
                Text(note)
                    .foregroundStyle(store.purchaseError == nil ? .secondary : ColorPalette.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    func devicePage(_ page: Page, shown: Bool, lit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    stageHeight = height
                }

            // A minimum height, or the shortest page's title sits lower than the tallest's and swiping moves the heading. A minimum so larger text grows rather than being cut off.
            VStack(alignment: .leading, spacing: 18) {
                heading(page.title, lit: lit)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 14)
                    .animation(motion(delay: 0.09), value: shown)

                if page.content.wordsAreHeld {
                    Text(page.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 18)
                        .animation(motion(delay: 0.16), value: shown)
                }

                if case .mac = page.device {
                    downloadLink
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 20)
                        .animation(motion(delay: 0.24), value: shown)
                }
            }
            .frame(minHeight: max(Self.bodyHeight, tallestWords), alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }

    /// It costs the page 22% of its brightness (see ``Sheen/paint``), and is drawn only on the page being looked at: the `TabView` builds neighbours too.
    func heading(_ title: String, lit: Bool) -> some View {
        Text(title)
            .font(DisplayFont.display(.largeTitle))
            .tracking(-1)
            .sheen(active: lit && !reduceMotion)
    }

    func motion(delay: Double) -> Animation? {
        reduceMotion ? nil : Motion.arrive.delay(delay)
    }

    var indicator: some View {
        let isRegular = horizontalSizeClass == .regular
        let dotSize: CGFloat = isRegular ? 8 : 6
        let activeWidth: CGFloat = isRegular ? 32 : 24

        return HStack(spacing: isRegular ? 8 : 6) {
            ForEach(0..<Self.pages.count, id: \.self) { page in
                Capsule()
                    .fill(page == index ? ColorPalette.ink : Color.white.opacity(0.22))
                    .frame(width: page == index ? activeWidth : dotSize, height: dotSize)
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.8), value: index)
        .padding(.top, isRegular ? 8 : 4)
        .padding(.bottom, isRegular ? 26 : 20)
        .accessibilityHidden(true)
    }

    /// The contents are taken away for one frame before animating in: setting the flag `false` and `true` in one update animates from `true` to `true`, which is nothing.
    func revealContent() {
        guard !reduceMotion else {
            contentVisible = true
            return
        }
        contentVisible = false
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation { contentVisible = true }
        }
    }

    var actions: some View {
        VStack(spacing: 2) {
            WelcomePrimaryButton(
                title: primaryTitle,
                action: primaryAction
            )
            .disabled(store.isPurchasing)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .padding(.top, 8)
    }

    var isLast: Bool { index == Self.pages.count - 1 }

    var isPlansPage: Bool {
        if case .plans = Self.pages[index].content { true } else { false }
    }

    private static var plansIndex: Int {
        pages.firstIndex { if case .plans = $0.content { true } else { false } } ?? pages.count - 1
    }

    /// Skipping still passes the plans, then lands on the Mac install step rather than leaving onboarding.
    func skip() {
        Analytics.onboardingSkipped(atPage: index)
        withAnimation(Motion.settle) { index = store.isPro ? Self.pages.count - 1 : Self.plansIndex }
    }

    var showsPlans: Bool { isPlansPage && !store.isPro }

    var primaryTitle: String {
        guard showsPlans else { return isLast ? String(localized: "Get started") : String(localized: "Next") }

        guard let chosen, let title = store.buttonTitle(for: chosen) else { return String(localized: "Start using Peering") }

        if store.isPurchasing { return String(localized: "Contacting the App Store…") }
        return title
    }

    func primaryAction() {
        guard showsPlans, let chosen,
              let product = store.product(for: chosen)
        else {
            advance()
            return
        }

        Task {
            await store.purchase(product)
            if store.isPro { advance() }
        }
    }

    /// A page swiped in was already seen arriving under the finger, so its contents are left alone; a page the button moves to brings its contents up afterwards.
    func advance() {
        guard !isLast else {
            Analytics.onboardingCompleted()
            onFinish()
            return
        }
        revealContent()
        withAnimation(Motion.arrive) { index += 1 }
    }
}
