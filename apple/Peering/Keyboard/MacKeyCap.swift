import SwiftUI
import UIKit

/// A modifier's state on its key: latched for the next key, or locked by a second tap.
enum MacKeyEmphasis { case plain, latched, locked }

/// One key of the on-screen Mac keyboard. Acts on touch down, as a hardware key does, through a drag gesture rather than a Button, so several keys can be down at once under different fingers. A repeating key keeps firing while held.
struct MacKeyCap<Face: View>: View {
    var emphasis = MacKeyEmphasis.plain
    var repeatsWhileHeld = false
    let onDown: () -> Void
    var onUp: () -> Void = {}
    @ViewBuilder let face: () -> Face

    @State private var isDown = false
    @State private var repeatTask: Task<Void, Never>?

    private static var holdBeforeRepeating: Duration { .milliseconds(450) }
    private static var repeatInterval: Duration { .milliseconds(80) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        face()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(ColorPalette.ink)
            // A plain fill, not glass: glass on every key made the keyboard lag.
            .background(fill, in: shape)
            .overlay {
                if emphasis == .locked {
                    shape.strokeBorder(ColorPalette.ink, lineWidth: 1.5)
                }
            }
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in press() }
                    .onEnded { _ in release() }
            )
            .onDisappear(perform: release)
    }

    private var fill: Color {
        switch emphasis {
        case .latched, .locked: ColorPalette.selectedFill
        case .plain: Color.white.opacity(isDown ? 0.28 : 0.12)
        }
    }

    private func press() {
        guard !isDown else { return }
        isDown = true
        KeyHaptic.generator.impactOccurred()
        onDown()
        guard repeatsWhileHeld else { return }
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: Self.holdBeforeRepeating)
            while !Task.isCancelled {
                onDown()
                try? await Task.sleep(for: Self.repeatInterval)
            }
        }
    }

    private func release() {
        guard isDown else { return }
        isDown = false
        repeatTask?.cancel()
        repeatTask = nil
        onUp()
    }
}

/// One generator for every key: making one per press costs a few milliseconds on each touch.
@MainActor
private enum KeyHaptic {
    static let generator = UIImpactFeedbackGenerator(style: .light)
}
