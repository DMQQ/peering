import SwiftUI

/// Small tiles afloat on a step's photograph, each one thing the app does.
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
                // Spread down the picture from side to side, so each is read on its own.
                if index > 0 { Spacer(minLength: 0) }
                tile(chip, index: index)
                    .frame(maxWidth: .infinity, alignment: index.isMultiple(of: 2) ? .leading : .trailing)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 96)
        .padding(.bottom, 22)
    }

    private func tile(_ chip: Chip, index: Int) -> some View {
        let delay = 0.35 + Double(index) * 0.18
        // Off the clock, and only while its page is up: a looping phase animator here stacked animations until the main thread was full.
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moves || !isShown)) { timeline in
            Label {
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
            // The words below say the same at any size; past this a tile lost its end on a small phone.
            .dynamicTypeSize(...DynamicTypeSize.largestOverPicture)
            .offset(y: moves ? Self.float(at: timeline.date, index: index) : 0)
        }
        .opacity(isShown ? 1 : 0)
        .scaleEffect(isShown || !moves ? 1 : 0.9)
        .offset(y: isShown || !moves ? 0 : 14)
        .animation(Motion.settle.delay(isShown ? delay : 0), value: isShown)
    }

    /// Between 4 points up and 3 down, each tile at its own pace.
    private static func float(at date: Date, index: Int) -> CGFloat {
        let leg = 2.4 + Double(index) * 0.5
        return -0.5 - 3.5 * cos(date.timeIntervalSinceReferenceDate * .pi / leg)
    }
}
