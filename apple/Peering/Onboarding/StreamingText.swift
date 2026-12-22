import SwiftUI

/// Text that writes itself out the way a model's reply does, the newest letters still faint. The whole text is laid out from the start, so nothing under it moves.
struct StreamingText: View {
    let text: String
    let isActive: Bool
    var delay: Duration = .zero

    private static let step: Duration = .milliseconds(16)
    /// How many letters at the front are still coming up.
    private static let tail = 12

    @State private var revealed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(shown)
            .accessibilityLabel(text)
            .task(id: isActive) { await stream() }
    }

    private var shown: AttributedString {
        var result = AttributedString()
        for (index, letter) in text.enumerated() {
            var piece = AttributedString(String(letter))
            let age = Double(revealed - index) / Double(Self.tail)
            piece.foregroundColor = .white.opacity(reduceMotion ? 1 : min(max(age, 0), 1))
            result.append(piece)
        }
        return result
    }

    private func stream() async {
        revealed = 0
        guard isActive else { return }
        try? await Task.sleep(for: delay)
        while !Task.isCancelled, revealed < text.count + Self.tail {
            revealed += 1
            try? await Task.sleep(for: Self.step)
        }
    }
}
