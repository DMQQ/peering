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
    let arrowPad: ArrowPad
    let sendKey: (UInt16, Modifiers) -> Void

    private static let shortcutIDs = [
        "general.copy", "general.paste", "general.cut", "general.undo", "general.redo", "general.selectall",
        "general.save", "general.find", "general.newtab", "general.reopentab", "general.reload",
    ]

    private var shortcuts: [(action: SuggestedAction, isSuggested: Bool)] {
        let general = SuggestedActionCatalog.general
        let all = Self.shortcutIDs.compactMap { id in general.first { $0.id == id } }
        guard let context = model.suggestionContext else { return all.map { ($0, false) } }
        let suggested = ActionSuggester.shared.suggestions(for: context)
        let ordered = ActionSuggestionRanking.ordered(suggested: suggested, then: all)
        return ordered.enumerated().map { ($1, $0 < suggested.count) }
    }

    private static let functionKeyCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private struct ModifierKey {
        /// Nil on a Windows keyboard, whose keys carry the word alone.
        var symbol: String?
        let title: String
        var name: String?
        let bit: Modifiers
        let keyCode: UInt16
    }

    /// Left-hand keycodes: the protocol collapses left and right into one bit. A Windows host reads Command as Ctrl and Option as Alt.
    private var modifierKeys: [ModifierKey] {
        if model.hostPlatform == .windows {
            return [ModifierKey(title: "Ctrl", bit: .command, keyCode: 55), ModifierKey(title: "Shift", bit: .shift, keyCode: 56), ModifierKey(title: "Alt", bit: .option, keyCode: 58)]
        }
        return [
            ModifierKey(symbol: "command", title: "Cmd", name: String(localized: "Command"), bit: .command, keyCode: 55),
            ModifierKey(symbol: "shift", title: "Shift", bit: .shift, keyCode: 56),
            ModifierKey(symbol: "option", title: "Option", bit: .option, keyCode: 58),
            ModifierKey(symbol: "control", title: "Ctrl", name: String(localized: "Control"), bit: .control, keyCode: 59),
        ]
    }

    var body: some View {
        HStack(spacing: 6) {
            switch mode {
            case .keys:
                StripKey(label: .titled("escape", "Esc")) { sendKey(MacKeyCode.escape, []) }
                StripKey(label: .titled("arrow.right.to.line", String(localized: "Tab"))) { sendKey(MacKeyCode.tab, []) }
                ForEach(modifierKeys, id: \.keyCode) { key in
                    StripKey(label: key.symbol.map { .titled($0, key.title) } ?? .text(key.title), name: key.name, isOn: model.latchedModifiers.contains(key.bit)) {
                        model.toggleModifier(key.bit, keyCode: key.keyCode)
                    }
                }
                ArrowsStripKey(pad: arrowPad)
                StripKey(label: .titled("arrow.up.to.line", String(localized: "Home"))) { sendKey(MacKeyCode.home, []) }
                StripKey(label: .titled("arrow.down.to.line", String(localized: "End"))) { sendKey(MacKeyCode.end, []) }
                StripKey(label: .titled("chevron.up.2", String(localized: "Page up"))) { sendKey(MacKeyCode.pageUp, []) }
                StripKey(label: .titled("chevron.down.2", String(localized: "Page down"))) { sendKey(MacKeyCode.pageDown, []) }
            case .shortcuts:
                ForEach(shortcuts, id: \.action.id) { shortcut in
                    StripKey(label: .titled(shortcut.action.symbol, shortcut.action.title), isSuggested: shortcut.isSuggested) {
                        sendKey(shortcut.action.keyCode, shortcut.action.modifiers)
                    }
                }
                .task(id: model.suggestionContext?.cacheKey) {
                    if let context = model.suggestionContext { await ActionSuggester.shared.refresh(context) }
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
        case titled(String, String)
    }

    let label: Label
    var name: String?
    var isOn = false
    var isSuggested = false
    let action: () -> Void

    static let height: CGFloat = 40

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Group {
                switch label {
                case .text(let text):
                    Text(text).font(.footnote.weight(.medium)).lineLimit(1).padding(.horizontal, 14)
                case .symbol(let icon):
                    Image(systemName: icon).font(.system(size: 15, weight: .medium))
                case .titled(let icon, let title):
                    // The sparkle takes the icon's place: both beside a word read as two keys.
                    ChipLabel(symbol: isSuggested ? "sparkle" : icon, title: title).padding(.horizontal, 14)
                }
            }
            .foregroundStyle(ColorPalette.ink)
            .frame(minWidth: Self.height, minHeight: Self.height, maxHeight: Self.height)
            .glassSurface(in: Capsule(), tint: isOn ? ColorPalette.selectedFill : nil)
            .contentShape(Capsule())
        }
        .buttonStyle(StripKeyStyle())
        .accessibilityLabel(name ?? spokenText)
        .accessibilityHint(isSuggested ? String(localized: "Suggested") : "")
    }

    private var spokenText: String {
        switch label {
        case .text(let text), .titled(_, let text): text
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
            .animation(.highlight(configuration.isPressed), value: configuration.isPressed)
    }
}

#if DEBUG
#Preview("Keys", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .keys, arrowPad: ArrowPad(), sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}

#Preview("Shortcuts", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .shortcuts, arrowPad: ArrowPad(), sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}

#Preview("Function keys", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .functionKeys, arrowPad: ArrowPad(), sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}
#endif
