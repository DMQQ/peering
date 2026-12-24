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
                StripKey(label: .text("esc")) { sendKey(MacKeyCode.escape, []) }
                StripKey(label: .symbol("arrow.right.to.line"), name: String(localized: "tab")) { sendKey(MacKeyCode.tab, []) }
                ForEach(modifierKeys, id: \.keyCode) { key in
                    StripKey(label: .text(key.symbol), isOn: model.latchedModifiers.contains(key.bit)) {
                        model.toggleModifier(key.bit, keyCode: key.keyCode)
                    }
                }
                StripKey(label: .symbol("chevron.left"), name: String(localized: "Left")) { sendKey(MacKeyCode.left, []) }
                StripKey(label: .symbol("chevron.up"), name: String(localized: "Up")) { sendKey(MacKeyCode.up, []) }
                StripKey(label: .symbol("chevron.down"), name: String(localized: "Down")) { sendKey(MacKeyCode.down, []) }
                StripKey(label: .symbol("chevron.right"), name: String(localized: "Right")) { sendKey(MacKeyCode.right, []) }
                StripKey(label: .text("home")) { sendKey(MacKeyCode.home, []) }
                StripKey(label: .text("end")) { sendKey(MacKeyCode.end, []) }
                StripKey(label: .text("pg up")) { sendKey(MacKeyCode.pageUp, []) }
                StripKey(label: .text("pg dn")) { sendKey(MacKeyCode.pageDown, []) }
            case .shortcuts:
                ForEach(shortcuts, id: \.action.id) { shortcut in
                    StripKey(label: .text(shortcut.action.title), isSuggested: shortcut.isSuggested) {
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
                    HStack(spacing: 4) {
                        if isSuggested {
                            Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).opacity(0.7)
                        }
                        Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    }
                case .symbol(let icon): Image(systemName: icon).font(.system(size: 15, weight: .medium))
                }
            }
            .foregroundStyle(ColorPalette.ink)
            .padding(.horizontal, 12)
            .frame(minWidth: Self.height, minHeight: Self.height, maxHeight: Self.height)
            .glassSurface(in: RoundedRectangle(cornerRadius: 10, style: .continuous), tint: isOn ? ColorPalette.selectedFill : nil)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(StripKeyStyle())
        .accessibilityLabel(name ?? spokenText)
        .accessibilityHint(isSuggested ? String(localized: "Suggested") : "")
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
            .animation(.highlight(configuration.isPressed), value: configuration.isPressed)
    }
}

#if DEBUG
#Preview("Keys", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .keys, sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}

#Preview("Shortcuts", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .shortcuts, sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}

#Preview("Function keys", traits: .sizeThatFitsLayout) {
    KeyStrip(mode: .functionKeys, sendKey: { _, _ in })
        .previewEnvironment(.connected(.lan))
        .background(ColorPalette.backdrop)
}
#endif
