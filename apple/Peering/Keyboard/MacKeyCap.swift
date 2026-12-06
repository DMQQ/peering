import SwiftUI
import UIKit

/// One key of the on-screen Mac keyboard. Acts on touch down, as a hardware key does, through a drag gesture rather than a Button, so several keys can be down at once under different fingers. A repeating key keeps firing while held.
struct MacKeyCap<Face: View>: View {
    var isHighlighted = false
    var repeatsWhileHeld = false
    let onDown: () -> Void
    var onUp: () -> Void = {}
    @ViewBuilder let face: () -> Face

    @State private var isDown = false
    @State private var repeatTask: Task<Void, Never>?

    private static var holdBeforeRepeating: Duration { .milliseconds(450) }
    private static var repeatInterval: Duration { .milliseconds(80) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        face()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isHighlighted ? ColorPalette.ink : Color.primary)
            // A plain fill, not glass: sixty glass keys made the keyboard's entrance stutter.
            .background(isHighlighted ? ColorPalette.selectedFill : Color.white.opacity(isDown ? 0.26 : 0.13), in: shape)
            .scaleEffect(isDown ? 0.9 : 1)
            .animation(.easeOut(duration: 0.08), value: isDown)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in press() }
                    .onEnded { _ in release() }
            )
            .onDisappear(perform: release)
    }

    private func press() {
        guard !isDown else { return }
        isDown = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
