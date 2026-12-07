import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// The Mac keys in the keyboard bar's scrolling row, in place of a text field: the iPhone keyboard types, and this sends what it has no key for.
struct KeyStrip: View {
    enum Mode: CaseIterable {
        case keys, shortcuts, functionKeys

        var next: Mode {
            let all = Self.allCases
            return all[(all.firstIndex(of: self)! + 1) % all.count] // allCases always contains self.
        }

        var symbol: String {
            switch self {
            case .keys: "command"
            case .shortcuts: "bolt"
            case .functionKeys: "f.cursive"
            }
        }

        var name: String {
            switch self {
            case .keys: String(localized: "Keys")
            case .shortcuts: String(localized: "Shortcuts")
            case .functionKeys: String(localized: "Function keys")
            }
        }
    }

    @Environment(SessionModel.self) private var model
    let mode: Mode
    let sendKey: (UInt16, Modifiers) -> Void

    private struct Shortcut {
        let name: String
        let keyCode: UInt16
        let modifiers: Modifiers
    }

    private static var shortcuts: [Shortcut] {
        [
            Shortcut(name: String(localized: "Copy"), keyCode: 8, modifiers: .command),
            Shortcut(name: String(localized: "Paste"), keyCode: 9, modifiers: .command),
            Shortcut(name: String(localized: "Cut"), keyCode: 7, modifiers: .command),
            Shortcut(name: String(localized: "Undo"), keyCode: 6, modifiers: .command),
            Shortcut(name: String(localized: "Redo"), keyCode: 6, modifiers: [.command, .shift]),
            Shortcut(name: String(localized: "Select all"), keyCode: 0, modifiers: .command),
            Shortcut(name: String(localized: "Save"), keyCode: 1, modifiers: .command),
            Shortcut(name: String(localized: "Find"), keyCode: 3, modifiers: .command),
            Shortcut(name: String(localized: "New tab"), keyCode: 17, modifiers: .command),
            Shortcut(name: String(localized: "Reopen tab"), keyCode: 17, modifiers: [.command, .shift]),
            Shortcut(name: String(localized: "Reload"), keyCode: 15, modifiers: .command),
        ]
    }

    private static let functionKeyCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private struct ModifierKey {
        let symbol: String
        let bit: Modifiers
        let keyCode: UInt16
    }

    /// Left-hand keycodes: the protocol collapses left and right into one bit. A Windows host reads Command as Ctrl and Option as Alt.
    private var modifierKeys: [ModifierKey] {
        if model.hostPlatform == .windows {
            return [ModifierKey(symbol: "Ctrl", bit: .command, keyCode: 55), ModifierKey(symbol: "Shift", bit: .shift, keyCode: 56), ModifierKey(symbol: "Alt", bit: .option, keyCode: 58)]
        }
        return [
            ModifierKey(symbol: "⌘", bit: .command, keyCode: 55), ModifierKey(symbol: "⇧", bit: .shift, keyCode: 56),
            ModifierKey(symbol: "⌥", bit: .option, keyCode: 58), ModifierKey(symbol: "⌃", bit: .control, keyCode: 59),
        ]
    }

    var body: some View {
        HStack(spacing: 6) {
            switch mode {
            case .keys:
                StripKey(label: .text("esc")) { sendKey(53, []) }
                StripKey(label: .symbol("arrow.right.to.line"), name: String(localized: "tab")) { sendKey(48, []) }
                ForEach(modifierKeys, id: \.keyCode) { key in
                    StripKey(label: .text(key.symbol), isOn: model.latchedModifiers.contains(key.bit)) {
                        model.toggleModifier(key.bit, keyCode: key.keyCode)
                    }
                }
                StripKey(label: .symbol("arrowtriangle.left.fill"), name: String(localized: "Left")) { sendKey(123, []) }
                StripKey(label: .symbol("arrowtriangle.up.fill"), name: String(localized: "Up")) { sendKey(126, []) }
                StripKey(label: .symbol("arrowtriangle.down.fill"), name: String(localized: "Down")) { sendKey(125, []) }
                StripKey(label: .symbol("arrowtriangle.right.fill"), name: String(localized: "Right")) { sendKey(124, []) }
                StripKey(label: .text("home")) { sendKey(115, []) }
                StripKey(label: .text("end")) { sendKey(119, []) }
                StripKey(label: .text("pg up")) { sendKey(116, []) }
                StripKey(label: .text("pg dn")) { sendKey(121, []) }
            case .shortcuts:
                ForEach(Self.shortcuts, id: \.name) { shortcut in
                    StripKey(label: .text(shortcut.name)) { sendKey(shortcut.keyCode, shortcut.modifiers) }
                }
            case .functionKeys:
                ForEach(Array(Self.functionKeyCodes.enumerated()), id: \.offset) { index, code in
                    StripKey(label: .text("F\(index + 1)")) { sendKey(code, []) }
                }
            }
        }
    }
}

/// One key of the keyboard bar's row, all the same height and look. A plain `Button`, so the scroll view cancels it when the finger moves: keys that acted on touch down fired whenever the row was scrolled.
struct StripKey: View {
    enum Label {
        case text(String)
        case symbol(String)
    }

    let label: Label
    var name: String?
    var isOn = false
    let action: () -> Void

    static let height: CGFloat = 40

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Group {
                switch label {
                case .text(let text): Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                case .symbol(let icon): Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(isOn ? ColorPalette.onInk : .white)
            .padding(.horizontal, 12)
            .frame(minWidth: Self.height, minHeight: Self.height, maxHeight: Self.height)
            .background(isOn ? ColorPalette.ink : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(StripKeyStyle())
        .accessibilityLabel(name ?? spokenText)
    }

    private var spokenText: String {
        switch label {
        case .text(let text): text
        case .symbol(let icon): icon
        }
    }
}

/// Only the look of a press: no haptic on touch down, which buzzed on every scroll.
private struct StripKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
