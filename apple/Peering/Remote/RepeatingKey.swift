import SwiftUI
import UIKit

/// A key that acts on touch down and keeps acting while held, as the system keyboard's delete and arrows do. A `Button` fires on release.
struct RepeatingKey<Face: View>: View {
    let label: String
    let press: () -> Void
    /// Drawn for whether the key is down.
    @ViewBuilder let face: (Bool) -> Face

    @State private var repeatTask: Task<Void, Never>?

    private static var holdBeforeRepeating: Duration { .milliseconds(450) }
    private static var repeatInterval: Duration { .milliseconds(80) }

    var body: some View {
        face(repeatTask != nil)
            .animation(.easeOut(duration: 0.12), value: repeatTask == nil)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in start() }
                    .onEnded { _ in stop() }
            )
            .onDisappear(perform: stop)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { press() }
    }

    private func start() {
        guard repeatTask == nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        press()
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: Self.holdBeforeRepeating)
            while !Task.isCancelled {
                press()
                try? await Task.sleep(for: Self.repeatInterval)
            }
        }
    }

    private func stop() {
        repeatTask?.cancel()
        repeatTask = nil
    }
}
