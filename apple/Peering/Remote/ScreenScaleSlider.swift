import SwiftUI

/// Steps the Mac's screen larger or back, as far as its display has sharp modes to go. A step is a display mode switch on the Mac and the picture is rebuilt each time, so the change follows the thumb once it has rested a moment instead of firing on every notch it passes.
struct ScreenScaleSlider: View {
    let steps: Int
    let current: Int
    var onEditingChanged: (Bool) -> Void = { _ in }
    let commit: (Int) -> Void

    @State private var dragged: Double?
    @State private var pending: Task<Void, Never>?

    private static let rest: Duration = .milliseconds(420)

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "textformat.size.smaller")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Slider(
                value: Binding(get: { dragged ?? Double(current) }, set: { dragged = $0 }),
                in: 0...Double(max(steps, 1)),
                step: 1
            ) { editing in
                onEditingChanged(editing)
                guard !editing else { return }
                settle(after: .zero)
            }
            .tint(ColorPalette.accent)
            .disabled(steps == 0)
            .sensoryFeedback(.selection, trigger: dragged.map { Int($0.rounded()) })
            Image(systemName: "textformat.size.larger")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onChange(of: dragged) { _, value in
            guard value != nil else { return }
            settle(after: Self.rest)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mac screen size")
    }

    private func settle(after delay: Duration) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let value = dragged else { return }
            dragged = nil
            let step = Int(value.rounded())
            if step != current { commit(step) }
        }
    }
}
