import SwiftUI
import UIKit

/// A modifier's state on its key: latched for the next key, or locked by a second tap.
enum MacKeyEmphasis { case plain, latched, locked }

/// One key of the on-screen Mac keyboard. Acts on touch down, as a hardware key does, through a drag gesture rather than a Button, so several keys can be down at once under different fingers. A repeating key keeps firing while held.
struct MacKeyCap<Face: View>: View {
    var emphasis = MacKeyEmphasis.plain
    var repeatsWhileHeld = false
    /// Shown enlarged above the key while it is down, as the iPhone keyboard does, since the finger covers the cap.
    var preview: String?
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
            .overlay(alignment: .top) {
                if isDown, let preview {
                    MacKeyPreview(text: preview).alignmentGuide(.top) { $0[.bottom] + 4 }
                }
            }
            .scaleEffect(isDown ? 1.06 : 1)
            .animation(.easeOut(duration: 0.08), value: isDown)
            .zIndex(isDown ? 1 : 0)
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
        case .plain: Color.white.opacity(isDown ? 0.34 : 0.12)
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

private struct MacKeyPreview: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 30))
            .foregroundStyle(ColorPalette.ink)
            .frame(width: 46, height: 52)
            .background(ColorPalette.backdrop, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 1) }
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// One generator for every key: making one per press costs a few milliseconds on each touch.
@MainActor
private enum KeyHaptic {
    static let generator = UIImpactFeedbackGenerator(style: .light)
}
