import SwiftUI

/// The pairing screens' shape: one column upright; sideways, the heading beside the steps, scrolled to the current one, since a single column left the code under the fold and the keyboard.
struct PairingLayout<Header: View, Steps: View, Footer: View>: View {
    /// The step to keep in view, as tagged with `.id` by the caller.
    let currentStep: Int
    var spacing: CGFloat = 28
    /// Less under a navigation bar, which has already made room.
    var topPadding: CGFloat = 48
    @ViewBuilder var header: () -> Header
    @ViewBuilder var steps: () -> Steps
    @ViewBuilder var footer: () -> Footer

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.insideFormSheet) private var insideFormSheet

    private static var footerFade: CGFloat { 24 }

    /// Full strength behind the footer's words and fading out only above them: they carry no surface of their own, so any step still showing there runs into them.
    private var footerBackdrop: some View {
        (insideFormSheet ? ColorPalette.sheetBackdrop : ColorPalette.backdrop)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.footerFade)
                    Color.black
                }
            }
            .ignoresSafeArea(edges: .bottom)
    }

    var body: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    header()
                    Spacer(minLength: 8)
                    footer()
                }
                .padding(.vertical, 16)
                .frame(maxWidth: 300)
                ScrollViewReader { scroll in
                    ScrollView {
                        steps().padding(.vertical, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: currentStep, initial: true) { _, step in
                        withAnimation(Motion.settle) { scroll.scrollTo(step, anchor: .top) }
                    }
                }
                .frame(maxWidth: 460)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    header()
                    steps()
                }
                .padding(.horizontal, 22)
                .padding(.top, topPadding)
                .padding(.bottom, 24)
                .frame(maxWidth: 460, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                footer()
                    .padding(.top, Self.footerFade)
                    .background { footerBackdrop }
            }
        }
    }
}
