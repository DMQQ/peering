import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    // MARK: - The six controls

    var modeButton: some View {
        RailButton(
            icon: interactionMode.symbol,
            label: interactionMode.label,
            selected: interactionMode != .control
        ) {
            withAnimation(Motion.settle) { interactionMode = interactionMode.toggled }
        }
    }

    var sourcesButton: some View {
        RailButton(
            icon: "rectangle.on.rectangle",
            label: String(localized: "Apps"),
            selected: openPanel == .sources
        ) {
            withAnimation(Motion.settle) { openPanel = openPanel == .sources ? nil : .sources }
        }
    }

    /// Its height is pinned for the reason the rest of the cell is drawn: a cell is one button
    /// tall, and a cell that can be *any* height is one the layout will happily make tall. A view
    /// constrained in width alone is still flexible in height, and `Color.clear` is the most
    /// flexible thing there is, so the second row of the open dock stretched to take whatever
    /// the column had going spare, and the bar grew over the picture. The buttons beside it could
    /// not do that: they carry a height of their own, which is what a cell's is supposed to be.
    var emptyDockSlot: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: ChromeMetrics.buttonHeight)
            .allowsHitTesting(false)
    }

    var keysButton: some View {
        RailButton(
            icon: model.showKeyboard ? "keyboard.fill" : "keyboard",
            label: String(localized: "Keyboard"),
            selected: model.showKeyboard
        ) { model.showKeyboard.toggle() }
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
                openPanel = openPanel == .trackpad ? nil : .trackpad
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

    var escapeButton: some View {
        RailButton(icon: "escape", label: "Esc") { sendKey(keyCode: 53) }
    }

    var tabButton: some View {
        RailButton(icon: "arrow.right.to.line", label: String(localized: "Tab")) { sendKey(keyCode: 48) }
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
        [
            QuickAction(chord: commandChord("C"), label: String(localized: "Copy"), accessibilityLabel: String(localized: "Copy")) {
                sendKey(keyCode: 8, modifiers: [.command])
            },
            QuickAction(chord: commandChord("V"), label: String(localized: "Paste"), accessibilityLabel: String(localized: "Paste")) {
                sendKey(keyCode: 9, modifiers: [.command])
            },
            QuickAction(chord: commandChord("Z"), label: String(localized: "Undo"), accessibilityLabel: String(localized: "Undo")) {
                sendKey(keyCode: 6, modifiers: [.command])
            },
            QuickAction(chord: commandChord("X"), label: "Cut", accessibilityLabel: "Cut") {
                sendKey(keyCode: 7, modifiers: [.command])
            },
            QuickAction(chord: quitChord, label: String(localized: "Quit"), accessibilityLabel: String(localized: "Quit active application")) {
                confirmsQuitApplication = true
            },
        ]
    }

    private func commandChord(_ letter: String) -> String {
        model.hostPlatform == .windows ? "Ctrl+\(letter)" : "⌘\(letter)"
    }

    var quitChord: String { model.hostPlatform == .windows ? "Alt+F4" : "⌘Q" }

    /// The shortcut that quits the active application on the host.
    func quitActiveApplication() {
        if model.hostPlatform == .windows {
            sendKey(keyCode: 118, modifiers: [.option])
        } else {
            sendKey(keyCode: 12, modifiers: [.command])
        }
    }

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
        let pointerColumn = ChromeMetrics.quickKeySize + ChromeMetrics.panelGap + joystickRadius * 2
        let reserved = pointerColumn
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
            // The *open* dock is reserved rather than the shut one, so that opening it while a
            // panel is up does not push the panel's own first row off the top of the display.
            // ``ChromeMetrics/dockStandingHeight`` rather than the card's height, because the
            // dots under the card are part of what is standing on the picture.
            reserved = ChromeMetrics.dockStandingHeight
                + ChromeMetrics.panelGap
                + ChromeMetrics.edgeInset * 2
                + Self.statusBarHeight
        }
        return max(140, available.height - reserved)
    }

    static let statusBarHeight: CGFloat = 44

    /// A panel opens beside the rail it came from where there is room for the two side by side: against the foldable's right rail, and the iPad's left one. An iPhone on its side keeps the centred panel.
    var panelAlignmentBesideRail: Alignment {
        if DeviceScene.isBookShaped { return .trailing }
        return UIDevice.current.userInterfaceIdiom == .pad ? .leading : .center
    }

    var panelLeadingGapBesideRail: CGFloat {
        guard !DeviceScene.isBookShaped, UIDevice.current.userInterfaceIdiom == .pad else { return 0 }
        return ChromeMetrics.edgeInset + ChromeMetrics.panelWidth + ChromeMetrics.panelGap
    }

    var settingsButton: some View {
        RailButton(icon: "gearshape", label: String(localized: "Settings"), selected: openPanel == .settings) {
            withAnimation(Motion.settle) { openPanel = openPanel == .settings ? nil : .settings }
        }
    }

    var returnKey: some View {
        QuickKeyButton(icon: "return", label: String(localized: "Enter"), caption: String(localized: "Enter")) { model.pressReturn() }
    }

    /// ⌘[ is the other spelling of Back and the one that first went here, and it does not work
    /// everywhere: an arrow key reports the same key code on every keyboard layout, while `[`
    /// is matched by the *character* the key produces, so on a layout that puts the bracket
    /// behind a modifier the shortcut never fires. Back is ⌘← in Safari, Chrome, Finder and
    /// System Settings alike, and the arrow cannot be misread by a layout.
    var backKey: some View {
        QuickKeyButton(icon: "chevron.backward", label: String(localized: "Back"), size: 46, caption: String(localized: "Back")) {
            sendKey(keyCode: 123, modifiers: [.command])
        }
    }

    /// The stick with its orbit of app keys; the orbit is drawn outside the stick's frame, into the room the old Back key held.
    func orbitingJoystick(angles: [Double]) -> some View {
        joystick()
            .overlay {
                JoystickOrbit(angles: angles) { sendKey(keyCode: $0.keyCode, modifiers: $0.modifiers) }
            }
    }

    var pointerColumn: some View {
        VStack(alignment: .trailing, spacing: ChromeMetrics.panelGap) {
            returnKey
                .frame(width: joystickRadius * 2)
            HStack(alignment: .bottom, spacing: ChromeMetrics.panelGap) {
                Color.clear.frame(width: JoystickOrbit.keySize, height: JoystickOrbit.keySize)
                orbitingJoystick(angles: [196, 162, 128])
            }
        }
    }

    func joystick(radius: CGFloat = joystickRadius) -> some View {
        JoystickView(
            onMove: sendJoystick,
            onTap: sendJoystickClick,
            onRightClick: sendJoystickRightClick,
            onDoubleTap: changePointerSpeed,
            speedText: speedBadge,
            pointSize: model.capturePointSize,
            radius: radius
        )
    }

    func changePointerSpeed() {
        withAnimation(Motion.tap) { model.cyclePointerSpeed() }
        speedBadge = model.pointerSpeedLabel
        speedBadgeTask?.cancel()
        speedBadgeTask = Task {
            try? await Task.sleep(for: .seconds(1.1))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.tap) { speedBadge = nil }
        }
    }

    /// iPhone it has somewhere safe to land: the landscape camera-housing safe area on that edge
    /// absorbs it. An iPad's landscape safe area carries no such margin, so the same push there
    /// carried the column straight past the physical edge of the display, which is the bug this
    /// idiom check exists to avoid. `UIDevice`'s idiom rather than the horizontal size class,
    /// because a Pro Max in landscape is `.regular` too and still has the housing margin the
    /// centring depends on.
    var joystickColumnOffset: CGFloat {
        guard UIDevice.current.userInterfaceIdiom != .pad else { return 0 }
        return (joystickRadius * 2 - ChromeMetrics.panelWidth) / 2
    }
}
