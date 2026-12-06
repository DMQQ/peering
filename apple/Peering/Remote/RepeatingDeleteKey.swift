import SwiftUI
import UIKit

/// The keyboard's own delete key, on the bar: one press deletes one character, holding it keeps deleting as the system key does.
struct RepeatingDeleteKey: View {
    var large = false
    let deleteOnce: () -> Void

    @State private var repeatTask: Task<Void, Never>?

    private static let holdBeforeRepeating: Duration = .milliseconds(450)
    private static let repeatInterval: Duration = .milliseconds(80)

    var body: some View {
        let size = large ? CGSize(width: 54, height: 42) : CGSize(width: 40, height: 32)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Image(systemName: "delete.left")
            .font(.system(size: large ? 18 : 14, weight: .semibold))
            .frame(minWidth: large ? size.width : 28, idealWidth: size.width, maxWidth: size.width, minHeight: size.height, maxHeight: size.height)
            .glassSurface(in: shape, interactive: true)
            .scaleEffect(repeatTask == nil ? 1 : 0.86)
            .animation(.easeOut(duration: 0.12), value: repeatTask == nil)
            .contentShape(shape)
            // A Button fires on release; the system key deletes on touch down and repeats while held.
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in startDeleting() }
                    .onEnded { _ in stopDeleting() }
            )
            .onDisappear(perform: stopDeleting)
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Delete"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { deleteOnce() }
    }

    private func startDeleting() {
        guard repeatTask == nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        deleteOnce()
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: Self.holdBeforeRepeating)
            while !Task.isCancelled {
                deleteOnce()
                try? await Task.sleep(for: Self.repeatInterval)
            }
        }
    }

    private func stopDeleting() {
        repeatTask?.cancel()
        repeatTask = nil
    }
}
