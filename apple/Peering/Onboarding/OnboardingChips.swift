import SwiftUI

/// Small glass tiles afloat on a step's photograph, each one thing the app does.
struct OnboardingChips: View {
    struct Chip {
        let symbol: String
        let text: String
    }

    let chips: [Chip]
    let isShown: Bool
    var moves: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(chips.enumerated()), id: \.offset) { index, chip in
                // The first rides high on the left and the last low on the right, clear of the middle of the picture.
                if index > 0 { Spacer(minLength: 0) }
                tile(chip, index: index)
                    .frame(maxWidth: .infinity, alignment: index == 0 ? .leading : .trailing)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 96)
        .padding(.bottom, 22)
    }

    private func tile(_ chip: Chip, index: Int) -> some View {
        let delay = 0.35 + Double(index) * 0.18
        return Label {
            Text(chip.text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ColorPalette.ink)
        } icon: {
            Image(systemName: chip.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ColorPalette.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassSurface(in: Capsule())
        // Phased rather than repeatForever, which stops for good when the page is laid out again.
        .phaseAnimator(moves ? [false, true] : [false]) { content, isUp in
            content.offset(y: isUp ? -4 : 3)
        } animation: { _ in
            .easeInOut(duration: 2.4 + Double(index) * 0.5)
        }
        .opacity(isShown ? 1 : 0)
        .scaleEffect(isShown || !moves ? 1 : 0.9)
        .offset(y: isShown || !moves ? 0 : 14)
        .animation(Motion.settle.delay(isShown ? delay : 0), value: isShown)
    }
}
