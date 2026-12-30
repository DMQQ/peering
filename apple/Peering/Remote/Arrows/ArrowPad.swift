import SwiftUI

/// Whether a dock's or a key row's arrows are up. A class, so opening them redraws the button and the card and not the screen that holds both.
@MainActor @Observable
final class ArrowPad {
    var isOpen = false

    static let symbol = "arrow.up.and.down.and.arrow.left.and.right"
    static var title: String { String(localized: "Arrows") }
}

/// The dock's or rail's one button for the four arrows.
struct ArrowsRailButton: View {
    let pad: ArrowPad

    var body: some View {
        RailButton(icon: ArrowPad.symbol, label: ArrowPad.title, selected: pad.isOpen) { pad.isOpen.toggle() }
            .arrowPadButton(pad)
    }
}

/// The same button for the row of keys over the keyboard.
struct ArrowsStripKey: View {
    let pad: ArrowPad

    var body: some View {
        StripKey(label: .symbol(ArrowPad.symbol), name: ArrowPad.title, isOn: pad.isOpen) { pad.isOpen.toggle() }
            .arrowPadButton(pad)
    }
}

struct ArrowPadButtonBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Marks the button the card stands on. The card goes with it, as when the row it is in leaves the screen.
    func arrowPadButton(_ pad: ArrowPad) -> some View {
        anchorPreference(key: ArrowPadButtonBounds.self, value: .bounds) { $0 }
            .onDisappear { pad.isOpen = false }
    }

    /// Lets the arrows stand over this dock, rail or row. Outside anything that clips, or the card is cut off.
    func arrowPad(_ pad: ArrowPad, side: ArrowPadPlace.Side, press: @escaping (ArrowKey) -> Void) -> some View {
        overlayPreferenceValue(ArrowPadButtonBounds.self) { button in
            ArrowPadLayer(pad: pad, side: side, button: button, press: press)
        }
    }
}
