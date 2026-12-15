import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

/// A shell on a server.
struct SSHTerminalScreen: View {
    let model: SSHModel
    let terminal: SSHTerminal
    /// The editor is a sheet of the Servers screen, which owns its state.
    let editHost: (SSHHost) -> Void

    /// The saved commands. Owned by the app because the Mac's terminals show the same list.
    @Environment(QuickCommands.self) private var quickCommands

    @AppStorage(PreferenceKeys.hasSeenTourShell) var hasSeenTourShell = false
    @AppStorage(PreferenceKeys.hasSeenTourTerminal) var hasSeenTourTerminal = false

    @State var command = ""
    /// Not @FocusState: the field is a UITextField owning its responder status, and SwiftUI clears a @FocusState no .focused() claimed.
    @State var inputFocused = false
    @State private var stickToBottom = true
    @State private var isEditingQuickCommands = false

    @State var isBrowsing = false

    @State private var isShowingForwards = false

    private var portsSymbol: String {
        if model.hasBrokenForward(on: terminal.host) { return "exclamationmark.triangle" }
        return model.hasRunningForward(on: terminal.host) ? "point.3.connected.trianglepath.dotted" : "point.3.filled.connected.trianglepath.dotted"
    }

    private var portsTint: Color {
        if model.hasBrokenForward(on: terminal.host) { return ColorPalette.caution }
        return model.hasRunningForward(on: terminal.host) ? ColorPalette.accent : .secondary
    }
    @State var showsHiddenFiles = false

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
                .tourAnchor(.shellTabs)
                .terminalEndPrompt(
                    name: model.pendingClose?.title ?? "",
                    detail: String(localized: "The shell on the server stops, along with anything running in it. Your other shells are left alone."),
                    isPresented: Binding(
                        get: { model.pendingClose != nil },
                        set: { if !$0 { model.pendingClose = nil } }
                    ),
                    onEnd: {
                        guard let terminal = model.pendingClose else { return }
                        model.close(terminal)
                        model.pendingClose = nil
                    }
                )
            if isBrowsing {
                browsing
            } else if !canType {
                ended
            } else {
                output
                    .tourAnchor(.shellOutput)
                TerminalDeck(
                    commands: quickCommands.all,
                    run: { model.run($0, on: terminal) },
                    remove: { quickCommands.delete($0) },
                    edit: { isEditingQuickCommands = true },
                    send: { model.send(Data($0.utf8), to: terminal) },
                    isEnabled: canType
                )
                .tourAnchor(.terminalDeck)
                input
                    .tourAnchor(.terminalInput)
            }
        }
        // On the screen's own stack: a preference does not travel out through a navigation container.
        .firstRunTours(dueTours) { $0.markSeen() }
        .sheet(isPresented: $isEditingQuickCommands) {
            SSHQuickCommandsEditor(commands: quickCommands)
                .formSheetBackground()
        }
        .background(ColorPalette.backdrop)
        // No tab bar: this is the Servers tab's root, and the bar would sit a few points under the line the cursor is on.
        .toolbar(.hidden, for: .tabBar)
        // Inline, not a two-line principal item: a taller principal view grows the navigation bar and pushes the tab strip down.
        .navigationTitle(terminal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // Leaving, not hanging up: the shell keeps running and SSHTab offers it back.
                Button("Servers", systemImage: "chevron.left") { model.leaveTerminal() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Same button on every plan; on a one-shell plan it is dimmed and the tap opens the plans.
                Button("New shell", systemImage: "plus") {
                    model.openAnotherShell(on: terminal)
                }
                .accessibilityHint("Opens another shell on \(terminal.host.displayName)")
            }
            if !terminal.host.forwards.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ports", systemImage: portsSymbol) {
                        isShowingForwards = true
                    }
                    .tint(portsTint)
                    .accessibilityHint("Shows the port forwards this shell is carrying")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("End", systemImage: "xmark.circle") { model.requestClose(terminal) }
                    .tint(ColorPalette.danger)
                    .accessibilityHint("Ends the shell on the server")
            }
        }
        .toolbarBackground(ColorPalette.backdrop, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear {
            inputFocused = true
            InAppBanner.shared.onScreen = .sshTerminal(terminal.id)
        }
        .onDisappear { InAppBanner.shared.leave(.sshTerminal(terminal.id)) }
        .sheet(isPresented: $isShowingForwards) {
            SSHForwardsSheet(host: terminal.host, model: model)
                .formSheetBackground()
        }
        // Read the new selection's own path, not browsingPath, which still describes the previous shell until the body rebuilds.
        .onChange(of: model.selectedTerminalID) { _, id in
            guard isBrowsing, let id, model.openShells.contains(where: { $0.id == id }) else { return }
            model.listDirectory(model.browsingPath(for: id), sessionID: id)
        }
    }

    // MARK: - Output

    @ViewBuilder
    private var output: some View {
        if terminal.output.isEmpty, case .connecting = terminal.phase {
            TerminalStarting(title: String(localized: "Connecting to \(terminal.host.displayName)"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            log
        }
    }

    private var log: some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(coloured)
                        .font(.system(size: fontSize, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(12)
                }
                Color.clear.frame(height: 1).id(Self.endMarker)
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { inputFocused = true }
            // Deliberately not .defaultScrollAnchor(.bottom): it re-pins on every redraw, so a full-screen program like htop dragged the view back to the bottom. Follow output only until the user scrolls up.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let fromBottom = geometry.contentSize.height
                    - (geometry.contentOffset.y + geometry.containerSize.height)
                return fromBottom <= Self.bottomSlack
            } action: { _, atBottom in
                stickToBottom = atBottom
            }
            .onChange(of: terminal.output.count) { _, _ in
                guard stickToBottom else { return }
                reader.scrollTo(Self.endMarker, anchor: .bottom)
            }
            .task {
                // The opening position: a shell already printing opens at the end of its output.
                reader.scrollTo(Self.endMarker, anchor: .bottom)
            }
            .background {
                // Tell the server the size, or full-screen programs lay out for the 80x24 PTY default. Measured on the log, not the screen, since the key strip and input row are not drawable area.
                GeometryReader { geometry in
                    Color.clear.onChange(of: geometry.size, initial: true) { _, size in
                        apply(size)
                    }
                }
            }
        }
    }

    private static let endMarker = "ssh-terminal-end"

    @AppStorage(PreferenceKeys.terminalTextSize) private var textSize = TerminalMetrics.TextSize.regular.rawValue

    private var fontSize: CGFloat { TerminalMetrics.TextSize.named(textSize).points }

    /// Not zero: a scroll view rarely lands exactly on the edge.
    private static let bottomSlack: CGFloat = 24

    private func apply(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let columns = TerminalMetrics.columns(forWidth: size.width, fontSize: fontSize)
        let measuredRows = TerminalMetrics.rows(forHeight: size.height, fontSize: fontSize)
        // Rows only ever grow: the keyboard and key deck shorten the log without changing the server's screen.
        // Read from the terminal, not this view: the view is reused when another tab is chosen, and its own copy once kept the last shell's size, so the next was never told its own.
        let rows = terminal.hasBeenSized ? max(terminal.rows, measuredRows) : measuredRows
        // The model sends nothing when the cell count is unchanged.
        model.resize(columns: columns, rows: rows, for: terminal)
    }

    private var coloured: AttributedString {
        guard !terminal.output.isEmpty else {
            return AttributedString(String(localized: "Nothing was printed."))
        }
        return TerminalPalette.attributed(terminal.styled, fontSize: fontSize)
    }

    /// The reason is in the panel, not appended to the log: a failed dial has no log, and the early return above once swallowed it whole.
    @ViewBuilder
    private var ended: some View {
        let panel = SSHShellEndedPanel(terminal: terminal, signsInWithKey: model.signsInWithKey(terminal)) { recovery in
            if recovery == .edit {
                editHost(model.savedHost(for: terminal) ?? terminal.host)
            } else {
                model.recover(terminal, with: recovery)
            }
        }
        if terminal.output.isEmpty {
            panel.frame(maxHeight: .infinity)
        } else {
            log
            panel
        }
    }

    // MARK: - Input

    private var input: some View {
        HStack(spacing: 8) {
            InputCapsule {
                TerminalCommandField(
                    text: $command,
                    isFocused: $inputFocused,
                    placeholder: String(localized: "Send a command"),
                    isEnabled: canType,
                    onSubmit: submit
                )
                // A `UITextField` has no intrinsic height, so the frame is set here.
                .frame(height: TerminalCommandField.height)

                if inputFocused {
                    TerminalHideKeyboardKey()
                }
            }
            .animation(Motion.tap, value: inputFocused)

            // An empty line sends Return on its own, which is what the deck's Enter key was.
            InputSendButton(
                symbol: command.isEmpty ? "return" : "arrow.up",
                isEnabled: canType,
                label: command.isEmpty ? "Enter" : "Send"
            ) {
                if command.isEmpty { model.send(Data("\r".utf8), to: terminal) } else { submit() }
            }
        }
        .inputBarMargins()
    }

    private func submit() {
        guard canType, !command.isEmpty else { return }
        if TerminalProgram.prefersSmallText(command) {
            textSize = TerminalMetrics.TextSize.tiny.rawValue
        }
        model.send(Data(command.utf8), to: terminal)
        model.send(Data("\r".utf8), to: terminal)
        command = ""
        // Kept up: closing the keyboard after every command makes a terminal on a phone unusable.
        inputFocused = true
    }
}
