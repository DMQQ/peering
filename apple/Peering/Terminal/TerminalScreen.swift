import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

/// One shell as its own screen. The Mac owns the PTY; this view displays its bounded byte history and sends exact input bytes over the authenticated session.
struct TerminalScreen: View {
    @State var currentID: UUID

    init(terminalID: UUID) {
        _currentID = State(initialValue: terminalID)
    }

    @Environment(SessionModel.self) var model
    @Environment(\.dismiss) var dismiss

    @State var command = ""
    /// A plain state flag, not `@FocusState`: nothing claims SwiftUI focus for the `UITextField`, so SwiftUI reset it to nil on each keystroke and `updateUIView` resigned the keyboard.
    @State var inputFocused = false

    /// Whether new output pulls the view down. Not `.defaultScrollAnchor(.bottom)`, which dragged the view back on every redraw.
    @State var stickToBottom = true

    @Environment(QuickCommands.self) var quickCommands
    @State var isEditingQuickCommands = false

    @State var showsHistory = false

    @State var isBrowsing = false
    /// Whether dotfiles are listed. The browser filters them itself, so the Mac sends everything.
    @State var showsHiddenFiles = false

    @State var pendingClose: RemoteTerminal?
    @State var renamingID: UUID?
    @State var renameText = ""

    @AppStorage(PreferenceKeys.hasSeenTourTerminal) var hasSeenTourTerminal = false

    /// The log's type size, shared with the SSH terminal.
    @AppStorage(PreferenceKeys.terminalTextSize) var textSize = TerminalMetrics.TextSize.regular.rawValue

    var fontSize: CGFloat { TerminalMetrics.TextSize.named(textSize).points }

    var dueTerminalTours: [Tour] {
        hasSeenTourTerminal ? [] : [.terminal]
    }

    var terminal: RemoteTerminal? {
        model.terminals.first { $0.id == currentID }
    }

    /// `nil` while the Mac's home path is unresolved. Kept on the model so it survives a rebuild or tab switch.
    var browsingPath: String? {
        model.browsingPath(for: currentID)
    }

    var body: some View {
        Group {
            if let terminal {
                VStack(spacing: 0) {
                    tabStrip
                    content(terminal)
                }
            } else {
                ended
            }
        }
        .background(ColorPalette.backdrop)
        // One flag shared with the SSH terminal, so the tips are not shown twice.
        .firstRunTours(dueTerminalTours) { $0.markSeen() }
        .navigationTitle(terminal?.name ?? String(localized: "Terminal"))
        .navigationBarTitleDisplayMode(.inline)
        // The header takes the terminal's colour; the system bar material looked like another app's chrome.
        .toolbarBackground(ColorPalette.backdrop, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(terminal?.name ?? String(localized: "Terminal"))
                    .font(.headline)
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onLongPressGesture {
                        guard let terminal else { return }
                        beginRename(terminal)
                    }
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityAction(named: Text("Rename")) {
                        if let terminal { beginRename(terminal) }
                    }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let terminal, terminal.isRunning || isBrowsing {
                    TerminalModeButton(isBrowsing: isBrowsing, carriesOwnSurface: false) { toggleBrowsing(terminal) }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let terminal {
                    Button { requestClose(terminal) } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("End \(terminal.name)"))
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    inputFocused = false
                }
            }
        }
        .terminalEndPrompt(
            name: pendingClose?.name ?? "",
            detail: String(localized: "The shell running in it stops. Your Mac and the rest of the terminals are left alone."),
            isPresented: Binding(
                get: { pendingClose != nil },
                set: { if !$0 { pendingClose = nil } }
            ),
            onEnd: {
                guard let terminal = pendingClose else { return }
                model.closeTerminal(terminal.id)
                pendingClose = nil
                dismiss()
            }
        )
        .onAppear {
            model.selectTerminal(currentID)
            InAppBanner.shared.onScreen = .terminal(currentID)
            model.noteOpenedTerminal(currentID)
        }
        .onDisappear { InAppBanner.shared.leave(.terminal(currentID)) }
        .chatZoomDestination(id: currentID)
        .onChange(of: InAppBanner.shared.openRequest) { _, target in
            guard case .terminal(let id) = target, id != currentID, model.terminals.contains(where: { $0.id == id }) else { return }
            currentID = id
        }
        .onChange(of: currentID) { _, id in
            model.selectTerminal(id)
            InAppBanner.shared.onScreen = .terminal(id)
            guard isBrowsing,
                  model.terminals.first(where: { $0.id == id })?.isRunning == true else { return }
            model.listDirectory(model.browsingPath(for: id), sessionID: id)
        }
        // A shell that is gone leaves the screen showing another one or leaves the cover. Nothing here fires for a shell being added.
        .onChange(of: model.terminals.map(\.id)) { _, ids in
            guard !ids.contains(currentID) else { return }
            if let next = ids.first {
                currentID = next
            } else {
                dismiss()
            }
        }
        .alert("Rename", isPresented: Binding(
            get: { renamingID != nil },
            set: { if !$0 { renamingID = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renamingID = nil }
            Button("Save") {
                if let id = renamingID {
                    model.renameTerminal(id, to: renameText.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                renamingID = nil
            }
        }
        .sheet(isPresented: $isEditingQuickCommands) {
            SSHQuickCommandsEditor(commands: quickCommands)
                .formSheetBackground()
        }
    }

    @ViewBuilder
    private func content(_ terminal: RemoteTerminal) -> some View {
        VStack(spacing: 0) {
            if isBrowsing {
                browsing(terminal)
            } else {
                output(terminal)
                if showsHistory, !model.terminalHistory.isEmpty { historyStrip(terminal.id) }
                // `self.` is load-bearing: unqualified, `send` resolves to Darwin's POSIX `send(2)`.
                TerminalDeck(
                    commands: quickCommands.all,
                    run: { model.sendTerminalInput($0.command, to: terminal.id) },
                    remove: { quickCommands.delete($0) },
                    // Making a command is Pro; running a saved one and the keys are not.
                    edit: { isEditingQuickCommands = true },
                    send: { self.send($0, to: terminal.id) },
                    isEnabled: terminal.isRunning
                )
                .tourAnchor(.terminalDeck)
                if let explanation = TerminalAssistant.shared.explanations[terminal.id] {
                    TerminalFailureCard(explanation: explanation) { fix in
                        command = fix
                        inputFocused = true
                        TerminalAssistant.shared.dismissExplanation(for: terminal.id)
                    } dismiss: {
                        TerminalAssistant.shared.dismissExplanation(for: terminal.id)
                    }
                }
                input(terminal)
                    .tourAnchor(.terminalInput)
            }
        }
    }

    private var ended: some View {
        VStack(spacing: 6) {
            Text("This terminal has ended.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ColorPalette.ink)
            Text("Open a new one from Mac terminals.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func requestClose(_ terminal: RemoteTerminal) {
        if terminal.isRunning || !terminal.output.isEmpty {
            pendingClose = terminal
        } else {
            model.closeTerminal(terminal.id)
            dismiss()
        }
    }
}
