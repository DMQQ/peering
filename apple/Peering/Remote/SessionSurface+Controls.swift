import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    // MARK: - The six controls

    var sourcesButton: some View {
        RailButton(
            icon: "square.grid.2x2",
            label: String(localized: "Apps"),
            selected: openPanel == .sources
        ) {
            withAnimation(Motion.settle) { openPanel = openPanel == .sources ? nil : .sources }
        }
    }

    var keysButton: some View {
        RailButton(
            icon: model.showKeyboard ? "keyboard.fill" : "keyboard",
            label: String(localized: "Keyboard"),
            selected: model.showKeyboard
        ) { model.showKeyboard.toggle() }
        .tourAnchor(.screenKeys)
    }

    var shortcutsButton: some View {
        RailButton(icon: "command", label: String(localized: "Shortcuts"), selected: openPanel == .shortcuts) {
            withAnimation(Motion.settle) {
                openPanel = openPanel == .shortcuts ? nil : .shortcuts
            }
        }
    }

    var trackpadButton: some View {
        RailButton(icon: "rectangle.and.hand.point.up.left", label: String(localized: "Trackpad"), selected: openPanel == .trackpad) {
            withAnimation(Motion.settle) {
                // Said before the panel changes: closing it is what would otherwise bring the trackpad straight back.
                isTrackpadDismissed = openPanel == .trackpad
                openPanel = isTrackpadDismissed ? nil : .trackpad
            }
        }
    }

    var clipboardButton: some View {
        RailButton(icon: "doc.on.clipboard", label: String(localized: "Clipboard"), selected: openPanel == .clipboard) {
            withAnimation(Motion.settle) {
                openPanel = openPanel == .clipboard ? nil : .clipboard
            }
        }
    }

    var filesButton: some View {
        RailButton(icon: "folder", label: String(localized: "Files"), selected: showsMacFilePicker) {
            showsMacFilePicker = true
        }
    }

    var escapeButton: some View {
        RailButton(icon: "escape", label: "Esc") { sendKey(keyCode: MacKeyCode.escape) }
    }

    var tabButton: some View {
        RailButton(icon: "arrow.right.to.line", label: String(localized: "Tab")) { sendKey(keyCode: MacKeyCode.tab) }
    }

    @ViewBuilder
    var landscapeQuickActions: some View {
        ForEach(quickActions) { quickAction in
            ShortcutRailButton(
                chord: quickAction.chord,
                label: quickAction.label,
                accessibilityLabel: quickAction.accessibilityLabel,
                action: quickAction.action
            )
        }
    }

    var quickActions: [QuickAction] {
        [EditShortcut.copy, .paste, .undo, .cut].map { edit in
            QuickAction(chord: commandChord(edit.letter), label: edit.title, accessibilityLabel: edit.title) {
                sendKey(keyCode: edit.keyCode, modifiers: [.command])
            }
        } + [
            QuickAction(chord: quitChord, label: String(localized: "Quit"), accessibilityLabel: String(localized: "Quit active application")) {
                model.destructiveRequest = .quitFrontmost
            },
        ]
    }

    private func commandChord(_ letter: String) -> String {
        model.hostPlatform == .windows ? "Ctrl+\(letter)" : "⌘\(letter)"
    }

    var quitChord: String { model.hostPlatform == .windows ? "Alt+F4" : "⌘Q" }

    @ViewBuilder
    var navigationButtons: some View {
        ForEach(DockControl.navigation) { control in
            dockControlView(control)
        }
    }

    /// Measured against the height the *chrome* is laid out in, not the canvas. The canvas ignores
    /// the safe area and the chrome does not, so the two differ by the home-indicator strip,
    /// sizing the rail against the larger number made it exactly that much too tall, and its last
    /// button ended up tucked under the return key.
    func railMaxHeight(in availableHeight: CGFloat) -> CGFloat {
        guard availableHeight > 0 else { return .infinity }
        let reserved = ChromeMetrics.quickKeySize
            + ChromeMetrics.bottomInset
            + ChromeMetrics.edgeInset * 3
            + ChromeMetrics.panelGap
        // Two buttons, no more: the old floor of 160 was above what a 393pt-tall phone has left, so it held the rail down over the pointer column however much room was missing.
        let twoButtons = ChromeMetrics.buttonHeight * 2 + ChromeMetrics.buttonGap + ChromeMetrics.railPadding * 2
        return max(twoButtons, availableHeight - reserved)
    }

    func ceiling(_ available: CGSize, _ isLandscape: Bool) -> CGFloat {
        guard available.height > 0 else { return .infinity }
        // What it has to stay clear of differs by orientation, and that is the whole reason this
        // takes a flag. In landscape the panel is drawn *over* the wheel and the pointer column,
        // so only the status pill above it needs room. In portrait it is stacked above them and
        // they are tall, the pointer column alone is 168 points, the dock another 70, so they
        // are reserved, or the panel would cover controls that are still meant to be usable.
        //
        // Reaching for the larger reserve in landscape is a mistake worth naming, because it
        // looks like the safe one. It is not: the ceiling is what a panel's contents are squeezed
        // into, and a panel that reserves for controls it is drawn *over* is a panel whose
        // contents are too short. That is what once held the desktop grid's tiles down to the
        // minimum however much width they had going spare.
        let reserved: CGFloat
        if isLandscape {
            reserved = ChromeMetrics.edgeInset * 2 + Self.statusBarHeight
        } else {
            reserved = ChromeMetrics.dockStandingHeight
                + ChromeMetrics.panelGap
                + ChromeMetrics.edgeInset * 2
                + Self.statusBarHeight
        }
        return max(140, available.height - reserved)
    }

    static let statusBarHeight: CGFloat = 44

    func appKeyRow(count: Int, inRail: Bool = false) -> some View {
        AppKeyRow(count: count, inRail: inRail, send: { sendKey(keyCode: $0.keyCode, modifiers: $0.modifiers) }, pressReturn: { model.pressReturn() })
    }
}
