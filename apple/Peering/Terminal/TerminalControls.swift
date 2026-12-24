import PeeringKit
import SSHCore
import SwiftUI

/// What the two terminals share under their output, built as the screen session is: a dock with pull-up panels, and with the keyboard up a key strip over it. Typing goes straight into the shell.
struct TerminalControls<Content: View>: View {
    @Binding var isTyping: Bool
    @Binding var openPanel: RemoteDockPanel?
    let shell: TerminalShell
    @ViewBuilder let content: () -> Content

    @State private var line = TypedLine()
    @State private var dictation = VoiceDictation()
    @State private var isEditingCommands = false
    @Environment(QuickCommands.self) private var quickCommands
    @AppStorage(PreferenceKeys.terminalTextSize) private var textSize = TerminalMetrics.TextSize.regular.rawValue

    /// A terminal's dock stands in from the sides as far as it stands up from the bottom edge, not from the safe area.
    private static var dockWidth: CGFloat { 0.9 }
    private static var dockRoom: CGFloat {
        max(0, RemoteDockControls.restingHeight + ChromeMetrics.bottomInset - DeviceScene.bottomInset)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                content()
                    // Whatever is showing fills, or the dock rides up under a short state.
                    .frame(maxHeight: .infinity)
                // Only the shut dock's room: a panel draws over the output rather than resizing the shell.
                if isTyping {
                    keyBar
                        .tourAnchor(.terminalInput)
                } else if showsDock {
                    Color.clear.frame(height: Self.dockRoom)
                }
            }
            if !isTyping, showsDock {
                RemoteDockControls(
                    items: items,
                    openPanel: openPanel,
                    panel: panel,
                    onClosePanel: closePanel,
                    widthFraction: Self.dockWidth
                )
                .tourAnchor(.terminalDeck)
                .padding(.bottom, ChromeMetrics.bottomInset)
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .background(alignment: .bottomLeading) { typingField }
        .onChange(of: shell.isEnabled) { _, isEnabled in
            if !isEnabled { isTyping = false }
        }
        .sheet(isPresented: $isEditingCommands) {
            SSHQuickCommandsEditor(commands: quickCommands)
                .formSheetBackground()
        }
    }

    private var showsDock: Bool { shell.isEnabled || shell.isBrowsing }

    private var typingField: some View {
        TerminalTypingCapture(
            isTyping: $isTyping,
            type: { text in
                line.type(text)
                shell.send(text)
            },
            delete: { count in
                for _ in 0..<count {
                    line.delete()
                    shell.send("\u{7F}")
                }
            },
            enter: enter,
            key: press
        )
        .frame(width: 2, height: 2)
        .opacity(0.02)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func enter() {
        if let command = line.submit() {
            // Before it is sent: a full-screen program lays out for eighty columns, which only the smallest size holds.
            if TerminalProgram.prefersSmallText(command) {
                textSize = TerminalMetrics.TextSize.tiny.rawValue
            }
            shell.submitted(command)
        }
        shell.send("\r")
    }

    private func press(_ bytes: String) {
        line.abandon()
        shell.send(bytes)
    }

    // MARK: - Keyboard up

    private var keyBar: some View {
        ZStack {
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        KeyboardDoneKey { isTyping = false }
                        StripKey(label: .symbol("mic.fill"), name: String(localized: "Dictate", table: "Dictation")) {
                            dictation.start { spoken, _ in
                                line.type(spoken)
                                shell.send(spoken)
                            }
                        }
                        Divider().frame(height: 24).overlay(Color.white.opacity(0.2))
                        stripKey("esc", "\u{1B}")
                        stripKey("tab", "\t")
                        stripKey("⌃C", "\u{03}")
                        stripKey("←", "\u{1B}[D")
                        stripKey("↑", "\u{1B}[A")
                        stripKey("↓", "\u{1B}[B")
                        stripKey("→", "\u{1B}[C")
                    }
                    .padding(.horizontal, 10)
                }
                StripKey(label: .symbol("return"), name: String(localized: "Return"), action: enter)
                    .padding(.trailing, 10)
            }
            .opacity(dictation.isActive ? 0 : 1)
            .allowsHitTesting(!dictation.isActive)
            dictationOverlay
        }
        .animation(Motion.settle, value: dictation.state)
        .padding(.vertical, 10)
        .glassSurface(in: RoundedRectangle(cornerRadius: ChromeMetrics.cornerRadius, style: .continuous))
        .padding(.horizontal, ChromeMetrics.edgeInset)
        .padding(.vertical, ChromeMetrics.edgeInset)
    }

    private func stripKey(_ title: String, _ bytes: String) -> some View {
        StripKey(label: .text(title)) { press(bytes) }
    }

    @ViewBuilder
    private var dictationOverlay: some View {
        switch dictation.state {
        case .listening:
            DictationOverlay(dictation: dictation, finish: { dictation.finish() }, cancel: { dictation.cancel() })
        case .denied, .unavailable:
            DictationNotice(denied: dictation.state == .denied) { dictation.dismissMessage() }
        case .idle:
            EmptyView()
        }
    }

    // MARK: - Dock

    private var items: [RemoteDockItem] {
        var items = [
            RemoteDockItem(id: "keyboard", icon: "keyboard", label: String(localized: "Keyboard")) {
                withAnimation(Motion.settle) {
                    openPanel = nil
                    isTyping = true
                }
            },
            RemoteDockItem(id: "keys", icon: "command", label: String(localized: "Keys"), panel: .keys) { toggle(.keys) },
            RemoteDockItem(id: "files", icon: "folder", label: String(localized: "Files"), isOn: shell.isBrowsing) {
                closePanel()
                shell.toggleFiles()
            },
        ]
        if shell.ports != nil {
            items.append(RemoteDockItem(
                id: "ports", icon: shell.portsSymbol, label: String(localized: "Ports"), panel: .ports) { toggle(.ports) })
        }
        if let newShell = shell.newShell {
            items.append(RemoteDockItem(id: "new", icon: "plus", label: String(localized: "New shell"), action: newShell))
        }
        return items
    }

    private var panel: AnyView? {
        switch openPanel {
        case .keys:
            AnyView(TerminalAllKeys(
                commands: quickCommands.all,
                run: shell.run,
                remove: { quickCommands.delete($0) },
                edit: { isEditingCommands = true },
                send: press,
                close: closePanel
            ))
        case .ports:
            shell.ports
        case .apps, .shortcuts, .desktops, nil:
            nil
        }
    }

    private func toggle(_ panel: RemoteDockPanel) {
        withAnimation(Motion.settle) { openPanel = openPanel == panel ? nil : panel }
    }

    private func closePanel() {
        withAnimation(Motion.settle) { openPanel = nil }
    }
}
