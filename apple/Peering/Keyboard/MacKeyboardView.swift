import RemoteCore
import SwiftUI

/// A MacBook keyboard drawn on the phone: every key is a real Mac key press. See ``MacKeyboardLayout`` for the keys and ``OneShotModifiers`` for how the modifiers behave. Caps lock is kept here and applied to letters, so the Mac's own caps state is never touched.
struct MacKeyboardView: View {
    var isCompact = false
    let onHide: () -> Void
    let onDictate: () -> Void

    @Environment(SessionModel.self) private var model
    @State private var modifiers = OneShotModifiers()
    @State private var capsLock = false
    @State private var page = MacKeyboardLayout.Page.letters

    private static let keySpacing: CGFloat = 5

    private var rowSpacing: CGFloat { isCompact ? 5 : 8 }
    /// As much of the screen as the dock's panels get, so the keys are big enough to hit. Both pages share it, so switching never moves the picture; the symbols page fits five rows into it.
    private var keyboardHeight: CGFloat {
        let screenHeight = DeviceScene.window?.screen.bounds.height ?? 800
        return isCompact ? screenHeight * 0.5 : screenHeight * 0.4
    }

    var body: some View {
        let rows = MacKeyboardLayout.rows(for: page)
        let rowHeight = (keyboardHeight - rowSpacing * CGFloat(rows.count - 1)) / CGFloat(rows.count)
        GeometryReader { geometry in
            VStack(spacing: rowSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let unit = keyUnit(for: row, width: geometry.size.width)
                    HStack(spacing: Self.keySpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, slot in
                            key(slot.key, isShortRow: rows.count > 4)
                                .frame(width: unit * slot.width, height: rowHeight)
                        }
                    }
                }
            }
        }
        .frame(height: keyboardHeight)
    }

    private func keyUnit(for row: [MacKeyboardLayout.Slot], width: CGFloat) -> CGFloat {
        let units = row.reduce(0) { $0 + $1.width }
        return (width - Self.keySpacing * CGFloat(row.count - 1)) / CGFloat(units)
    }

    private var shiftIsOn: Bool { model.latchedModifiers.contains(.shift) }

    @ViewBuilder
    private func key(_ key: MacKeyboardLayout.Key, isShortRow: Bool) -> some View {
        switch key {
        case .character(let base, let shifted, let keyCode):
            MacKeyCap(onDown: { press(keyCode, addingShift: capsLock && Self.isLetter(base: base, shifted: shifted)) }) {
                characterFace(base: base, shifted: shifted, isShortRow: isShortRow)
            }
        case .modifier(let bit, let keyCode, let symbol) where keyCode == MacKeyboardLayout.capsLockKeyCode:
            MacKeyCap(isHighlighted: capsLock, onDown: { capsLock.toggle() }) {
                Text(symbol).font(.system(size: 19, weight: .medium))
            }
            .accessibilityLabel(bit == .shift ? "caps lock" : symbol)
        case .modifier(let bit, let keyCode, let symbol):
            MacKeyCap(isHighlighted: model.latchedModifiers.contains(bit), onDown: {
                if modifiers.fingerDown(bit, latched: model.latchedModifiers) { model.toggleModifier(bit, keyCode: keyCode) }
            }, onUp: {
                if modifiers.fingerUp(bit), model.latchedModifiers.contains(bit) { model.toggleModifier(bit, keyCode: keyCode) }
            }) {
                Text(symbol).font(.system(size: 19, weight: .medium))
            }
        case .named(let systemImage, let keyCode):
            MacKeyCap(repeatsWhileHeld: true, onDown: { press(keyCode) }) {
                Image(systemName: systemImage).font(.system(size: isCompact ? 14 : 17, weight: .medium))
            }
        case .labelled(let label, let keyCode):
            MacKeyCap(onDown: { press(keyCode) }) {
                Text(verbatim: label).font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
            }
        case .space:
            MacKeyCap(onDown: { press(49) }) { Color.clear }
                .accessibilityLabel("space")
        case .hideKeyboard:
            MacKeyCap(onDown: onHide) {
                Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 13, weight: .medium))
            }
            .accessibilityLabel("Hide keyboard")
        case .switchPage(let target):
            MacKeyCap(onDown: { page = target }) {
                Text(verbatim: target == .symbols ? "123 F" : "ABC").font(.system(size: 14, weight: .medium))
            }
        case .dictation:
            MacKeyCap(onDown: onDictate) {
                Image(systemName: "mic.fill").font(.system(size: 12, weight: .medium))
            }
            .accessibilityLabel(String(localized: "Dictate", table: "Dictation"))
        }
    }

    /// Letters show one face that follows shift and caps lock; symbol keys show both characters, the shifted one above, as printed on a Mac.
    @ViewBuilder
    private func characterFace(base: String, shifted: String, isShortRow: Bool) -> some View {
        if Self.isLetter(base: base, shifted: shifted) {
            Text(verbatim: shiftIsOn != capsLock ? shifted : base).font(.system(size: isCompact ? 19 : 26))
        } else {
            VStack(spacing: isShortRow ? -1 : 1) {
                Text(verbatim: shifted).font(.system(size: isShortRow ? 11 : 13)).foregroundStyle(shiftIsOn ? .primary : .secondary)
                Text(verbatim: base).font(.system(size: isShortRow ? 17 : 20)).foregroundStyle(shiftIsOn ? .secondary : .primary)
            }
        }
    }

    /// The key goes with every modifier latched or held, plus shift for a letter while caps lock is on; the one-shot modifiers are let go after it.
    private func press(_ keyCode: UInt16, addingShift: Bool = false) {
        let latched = model.latchedModifiers
        let sent = addingShift ? latched.union(.shift) : latched
        model.send(.keyDown(keyCode: keyCode, modifiers: sent))
        model.send(.keyUp(keyCode: keyCode, modifiers: sent))
        let release = modifiers.keyPressed(latched: latched)
        for (bit, code) in Self.modifierKeyCodes where release.contains(bit) {
            model.toggleModifier(bit, keyCode: code)
        }
    }

    private static func isLetter(base: String, shifted: String) -> Bool {
        base.uppercased() == shifted && base != shifted
    }

    private static let modifierKeyCodes: [(Modifiers, UInt16)] = [(.command, 55), (.shift, 56), (.option, 58), (.control, 59)]
}
