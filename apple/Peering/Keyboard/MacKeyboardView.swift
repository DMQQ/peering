import RemoteCore
import SwiftUI

/// A MacBook keyboard drawn on the phone: every key is a real Mac key press. See ``MacKeyboardLayout`` for the keys and ``OneShotModifiers`` for how the modifiers behave.
struct MacKeyboardView: View {
    let keysHeight: CGFloat
    let onSwitchToSystemKeyboard: () -> Void
    let onHide: () -> Void
    let onDictate: () -> Void

    @Environment(SessionModel.self) private var model
    @State private var modifiers = OneShotModifiers()
    @State private var capsLock = false
    @State private var page = MacKeyboardLayout.Page.letters

    private static let keySpacing: CGFloat = 4
    private static let rowSpacing: CGFloat = 6

    var body: some View {
        VStack(spacing: 8) {
            toolbar
            keys
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            toolbarButton(String(localized: "Switch to the iPhone keyboard"), action: onSwitchToSystemKeyboard) {
                Text(verbatim: "ABC").font(.system(size: 15, weight: .semibold))
            }
            toolbarButton(
                page == .letters ? String(localized: "Show the arrows and navigation keys") : String(localized: "Show letters"),
                action: { page = page == .letters ? .navigation : .letters }
            ) {
                Image(systemName: page == .letters ? "globe" : "textformat.abc").font(.system(size: 17, weight: .medium))
            }
            Spacer(minLength: 0)
            toolbarButton(String(localized: "Dictate", table: "Dictation"), action: onDictate) {
                Image(systemName: "mic.fill").font(.system(size: 16, weight: .medium))
            }
            toolbarButton(String(localized: "Hide keyboard"), action: onHide) {
                Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 16, weight: .medium))
            }
        }
    }

    private func toolbarButton<Label: View>(_ name: String, action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 52, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
        .accessibilityLabel(name)
    }

    private var keys: some View {
        let rows = MacKeyboardLayout.rows(for: page)
        let totalHeight = rows.reduce(0) { $0 + $1.height }
        let unitHeight = (keysHeight - Self.rowSpacing * CGFloat(rows.count - 1)) / CGFloat(totalHeight)
        return GeometryReader { geometry in
            VStack(spacing: Self.rowSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let unit = keyUnit(for: row.slots, width: geometry.size.width)
                    HStack(spacing: Self.keySpacing) {
                        ForEach(Array(row.slots.enumerated()), id: \.offset) { _, slot in
                            key(slot.key)
                                .frame(width: unit * slot.width, height: unitHeight * CGFloat(row.height))
                        }
                    }
                }
            }
        }
        .frame(height: keysHeight)
    }

    private func keyUnit(for row: [MacKeyboardLayout.Slot], width: CGFloat) -> CGFloat {
        let units = row.reduce(0) { $0 + $1.width }
        return (width - Self.keySpacing * CGFloat(row.count - 1)) / CGFloat(units)
    }

    private var shiftIsOn: Bool { model.latchedModifiers.contains(.shift) }

    @ViewBuilder
    private func key(_ key: MacKeyboardLayout.Key) -> some View {
        switch key {
        case .character(let base, let shifted, let keyCode):
            let isLetter = Self.isLetter(base: base, shifted: shifted)
            let face = shownCharacter(base: base, shifted: shifted, isLetter: isLetter)
            MacKeyCap(preview: face, onDown: { press(keyCode, addingShift: capsLock && isLetter) }) {
                Text(verbatim: face).font(.system(size: isLetter ? 20 : 18))
            }
        case .capsLock:
            MacKeyCap(emphasis: capsLock ? .locked : .plain, onDown: { capsLock.toggle() }) {
                Image(systemName: "capslock").font(.system(size: 17, weight: .medium))
            }
            .accessibilityLabel(String(localized: "caps lock"))
        case .modifier(let bit, let keyCode, let symbol):
            MacKeyCap(emphasis: emphasis(for: bit), onDown: {
                if modifiers.fingerDown(bit, latched: model.latchedModifiers) { model.toggleModifier(bit, keyCode: keyCode) }
            }, onUp: {
                if modifiers.fingerUp(bit), model.latchedModifiers.contains(bit) { model.toggleModifier(bit, keyCode: keyCode) }
            }) {
                Text(verbatim: symbol).font(.system(size: 20, weight: .medium))
            }
        case .named(let systemImage, let keyCode):
            MacKeyCap(repeatsWhileHeld: true, onDown: { press(keyCode) }) {
                Image(systemName: systemImage).font(.system(size: 17, weight: .medium))
            }
        case .labelled(let label, let keyCode):
            MacKeyCap(onDown: { press(keyCode) }) {
                Text(verbatim: label)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.secondary)
            }
        case .space:
            MacKeyCap(onDown: { press(MacKeyboardLayout.spaceKeyCode) }) { Color.clear }
                .accessibilityLabel(String(localized: "space"))
        case .gap:
            Color.clear.accessibilityHidden(true)
        }
    }

    private func emphasis(for bit: Modifiers) -> MacKeyEmphasis {
        if modifiers.locked.contains(bit) { return .locked }
        return model.latchedModifiers.contains(bit) ? .latched : .plain
    }

    /// Letters follow shift and caps lock; every other character key shows what shift would print while shift is on, as the cap would need to on a Mac.
    private func shownCharacter(base: String, shifted: String, isLetter: Bool) -> String {
        if isLetter { return shiftIsOn != capsLock ? shifted : base }
        return shiftIsOn ? shifted : base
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
