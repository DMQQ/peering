import RemoteCore
import SwiftUI

/// A Mac keyboard drawn where the iPhone's would be: every key is a real Mac key press, and control, option and command sit on the bottom row. See ``MacKeyboardLayout`` for the keys and ``OneShotModifiers`` for how the modifiers behave.
struct MacKeyboardView: View {
    @Environment(SessionModel.self) private var model
    @State private var page = MacKeyboardLayout.Page.letters
    @State private var modifiers = OneShotModifiers()

    private static let keySpacing: CGFloat = 6
    private static let rowHeight: CGFloat = 54

    var body: some View {
        GeometryReader { geometry in
            let unit = keyUnit(for: geometry.size.width)
            VStack(spacing: 10) {
                ForEach(Array(MacKeyboardLayout.rows(for: page).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: Self.keySpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, slot in
                            key(slot.key)
                                .frame(width: unit * slot.width + Self.keySpacing * (slot.width - 1), height: Self.rowHeight)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: Self.rowHeight * 4 + 10 * 3)
        .padding(.top, 4)
    }

    /// One letter's width, chosen so the widest row fills the keyboard.
    private func keyUnit(for width: CGFloat) -> CGFloat {
        let rows = MacKeyboardLayout.rows(for: page)
        return rows.map { row in
            let units = row.reduce(0) { $0 + $1.width }
            return (width - Self.keySpacing * CGFloat(units - 1)) / CGFloat(units)
        }.min() ?? 30
    }

    @ViewBuilder
    private func key(_ key: MacKeyboardLayout.Key) -> some View {
        switch key {
        case .character(let base, let shifted, let keyCode):
            MacKeyCap(onDown: { press(keyCode) }) {
                Text(model.latchedModifiers.contains(.shift) ? shifted : base).font(.system(size: 23))
            }
        case .modifier(let bit, let keyCode, let symbol):
            MacKeyCap(isHighlighted: model.latchedModifiers.contains(bit), onDown: {
                if modifiers.fingerDown(bit, latched: model.latchedModifiers) { model.toggleModifier(bit, keyCode: keyCode) }
            }, onUp: {
                if modifiers.fingerUp(bit), model.latchedModifiers.contains(bit) { model.toggleModifier(bit, keyCode: keyCode) }
            }) {
                Text(symbol).font(.system(size: 18, weight: .medium))
            }
        case .named(let systemImage, let keyCode):
            MacKeyCap(repeatsWhileHeld: true, onDown: { press(keyCode) }) {
                Image(systemName: systemImage).font(.system(size: 16, weight: .medium))
            }
        case .space:
            MacKeyCap(onDown: { press(49) }) {
                Text("space").font(.system(size: 14)).foregroundStyle(.secondary)
            }
        case .switchPage(let target):
            MacKeyCap(onDown: { page = target }) {
                Text(verbatim: target == .symbols ? "123" : "ABC").font(.system(size: 15, weight: .medium))
            }
        }
    }

    /// The key goes with every modifier latched or held; the one-shot ones are let go after it.
    private func press(_ keyCode: UInt16) {
        let latched = model.latchedModifiers
        model.send(.keyDown(keyCode: keyCode, modifiers: latched))
        model.send(.keyUp(keyCode: keyCode, modifiers: latched))
        let release = modifiers.keyPressed(latched: latched)
        for (bit, code) in Self.modifierKeyCodes where release.contains(bit) {
            model.toggleModifier(bit, keyCode: code)
        }
    }

    private static let modifierKeyCodes: [(Modifiers, UInt16)] = [(.command, 55), (.shift, 56), (.option, 58), (.control, 59)]
}
