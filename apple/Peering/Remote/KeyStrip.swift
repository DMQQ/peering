import RemoteCore
import SwiftUI

/// The keyboard bar's one scrolling row of Mac keys, in place of a text field: the iPhone keyboard types, and this sends what it has no key for.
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

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                switch mode {
                case .keys:
                    textKey("esc", keyCode: 53)
                    symbolKey("arrow.right.to.line", keyCode: 48, name: String(localized: "tab"))
                    ModifierBar(large: true)
                    symbolKey("arrowtriangle.left.fill", keyCode: 123, name: String(localized: "Left"))
                    symbolKey("arrowtriangle.up.fill", keyCode: 126, name: String(localized: "Up"))
                    symbolKey("arrowtriangle.down.fill", keyCode: 125, name: String(localized: "Down"))
                    symbolKey("arrowtriangle.right.fill", keyCode: 124, name: String(localized: "Right"))
                    textKey("home", keyCode: 115)
                    textKey("end", keyCode: 119)
                    textKey("pg up", keyCode: 116)
                    textKey("pg dn", keyCode: 121)
                case .shortcuts:
                    ForEach(Self.shortcuts, id: \.name) { shortcut in
                        textKey(shortcut.name, keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
                    }
                case .functionKeys:
                    ForEach(Array(Self.functionKeyCodes.enumerated()), id: \.offset) { index, code in
                        textKey("F\(index + 1)", keyCode: code)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
    }

    private func textKey(_ label: String, keyCode: UInt16, modifiers: Modifiers = []) -> some View {
        Button { sendKey(keyCode, modifiers) } label: {
            Text(label)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 42)
                .glassSurface(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
    }

    private func symbolKey(_ icon: String, keyCode: UInt16, name: String) -> some View {
        Button { sendKey(keyCode, []) } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 42)
                .glassSurface(in: RoundedRectangle(cornerRadius: 10, style: .continuous), interactive: true)
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
        .accessibilityLabel(name)
    }
}
