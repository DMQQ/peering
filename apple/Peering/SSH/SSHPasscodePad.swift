import SwiftUI

/// The passcode dots and keys, shared by the set and unlock sheets.
struct PasscodeDots: View {
    let filled: Int
    let total: Int
    let isRejected: Bool

    var body: some View {
        HStack(spacing: 14) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .strokeBorder(
                        isRejected ? ColorPalette.danger : ColorPalette.ink.opacity(0.35),
                        lineWidth: 1.5
                    )
                    .background {
                        Circle().fill(
                            index < filled
                                ? (isRejected ? ColorPalette.danger : ColorPalette.ink)
                                : .clear
                        )
                    }
                    .frame(width: 14, height: 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement()
        .accessibilityLabel("\(filled) of \(total) digits entered")
    }
}

/// A fixed pad rather than a text field: no keyboard covering the sheet and no pasting non-digits.
struct PasscodePad: View {
    let onDigit: (Int) -> Void
    let onDelete: () -> Void

    private static let keySize: CGFloat = 68

    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 22) {
                    ForEach(1...3, id: \.self) { column in
                        digitKey(row * 3 + column)
                    }
                }
            }

            HStack(spacing: 22) {
                Color.clear.frame(width: Self.keySize, height: Self.keySize)
                digitKey(0)
                Button(action: onDelete) {
                    Image(systemName: "delete.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: Self.keySize, height: Self.keySize)
                        .contentShape(Circle())
                }
                .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
                .accessibilityLabel("Delete the last digit")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func digitKey(_ digit: Int) -> some View {
        Button { onDigit(digit) } label: {
            Text(String(digit))
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: Self.keySize, height: Self.keySize)
                .glassSurface(in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
    }
}

#if DEBUG
#Preview("Dots, empty", traits: .sizeThatFitsLayout) {
    PasscodeDots(filled: 0, total: 6, isRejected: false)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("Dots, partly entered", traits: .sizeThatFitsLayout) {
    PasscodeDots(filled: 3, total: 6, isRejected: false)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("Dots, rejected", traits: .sizeThatFitsLayout) {
    PasscodeDots(filled: 6, total: 6, isRejected: true)
        .padding(16)
        .background(ColorPalette.backdrop)
}

#Preview("Pad") {
    PasscodePad(onDigit: { _ in }, onDelete: {})
        .padding(16)
        .background(ColorPalette.backdrop)
}
#endif
