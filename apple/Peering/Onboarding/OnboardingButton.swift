import SwiftUI

/// The tour's one button: a white pill only as wide as it needs unless told to fill, with an arrow that keeps pointing onward and a light that passes over it.
struct OnboardingButton: View {
    let title: String
    var fillsWidth = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .font(.headline.weight(.bold))
                    .contentTransition(.numericText())
                arrow
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 30)
            .frame(minWidth: 220, maxWidth: fillsWidth ? .infinity : nil, minHeight: 56)
            .background(.white, in: Capsule())
            .overlay { if !reduceMotion { glint } }
            .contentShape(Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.95))
        // Wider and narrower with its word, on a spring.
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: title)
        .accessibilityLabel(title)
    }

    @ViewBuilder private var arrow: some View {
        let image = Image(systemName: "arrow.right").font(.subheadline.weight(.bold))
        if reduceMotion {
            image
        } else {
            image.phaseAnimator([0.0, 5.0]) { view, shift in
                view.offset(x: shift)
            } animation: { _ in
                .easeInOut(duration: 0.7)
            }
        }
    }

    private var glint: some View {
        GeometryReader { pill in
            LinearGradient(colors: [.clear, ColorPalette.accent.opacity(0.09), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: pill.size.width * 0.35)
                .phaseAnimator([false, true]) { view, across in
                    view.offset(x: across ? pill.size.width : -pill.size.width * 0.35)
                } animation: { across in
                    across ? .easeInOut(duration: 1.1).delay(1.6) : .linear(duration: 0)
                }
        }
        .clipShape(Capsule())
        .allowsHitTesting(false)
    }
}
