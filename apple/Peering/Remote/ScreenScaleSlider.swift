import SwiftUI

/// Steps the Mac's screen larger or back, as far as its display has sharp modes to go. A step is a display mode switch on the Mac and the picture is rebuilt each time, so the change is made when the thumb is lifted, not on every notch it passes.
struct ScreenScaleSlider: View {
    let steps: Int
    let current: Int
    var onEditingChanged: (Bool) -> Void = { _ in }
    let commit: (Int) -> Void

    @State private var dragged: Double?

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
                commitDragged()
            }
            .tint(ColorPalette.accent)
            .disabled(steps == 0)
            .sensoryFeedback(.selection, trigger: dragged.map { Int($0.rounded()) })
            Image(systemName: "textformat.size.larger")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mac screen size")
    }

    /// Only on release. A switch while the thumb was still down changed the Mac's display under the finger, the card re-laid out and the thumb jumped to the Mac's answer, which is why the slider stuttered and could be left only at its ends.
    private func commitDragged() {
        guard let value = dragged else { return }
        dragged = nil
        let step = Int(value.rounded())
        if step != current { commit(step) }
    }
}
