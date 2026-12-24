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
    @AppStorage(PreferenceKeys.hasSeenTourShell) var hasSeenTourShell = false
    @AppStorage(PreferenceKeys.hasSeenTourTerminal) var hasSeenTourTerminal = false

    @State var isTyping = false
    @State var openPanel: RemoteDockPanel?
    @State private var stickToBottom = true

    @State var isBrowsing = false

    @State var showsHiddenFiles = false

    var body: some View {
        Group {
            if showsStage {
                SSHConnectingStage(host: terminal.host, stage: terminal.connectStage) { model.close(terminal) }
                    .modifier(SSHGrowFromCard(model: model, host: terminal.host))
            } else {
                session
            }
        }
        .background(ColorPalette.backdrop)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(terminal.title)
        .endShellPrompt(model: model)
        .onAppear {
            isTyping = canType
            InAppBanner.shared.onScreen = .sshTerminal(terminal.id)
        }
        .onDisappear {
            model.savePreview(of: terminal)
            InAppBanner.shared.leave(.sshTerminal(terminal.id))
        }
        .onChange(of: terminal.phase, initial: true) { _, _ in showPendingPanel() }
        // Read the new selection's own path, not browsingPath, which still describes the previous shell until the body rebuilds.
        .onChange(of: model.selectedTerminalID) { _, id in
            guard isBrowsing, let id, model.openShells.contains(where: { $0.id == id }) else { return }
            model.listDirectory(model.browsingPath(for: id), sessionID: id)
        }
    }

    private var session: some View {
        VStack(spacing: 0) {
            TerminalHeader(back: { model.leaveTerminal() }, end: canType ? { model.requestClose(terminal) } : nil) {
                tabStrip
                    .tourAnchor(.shellTabs)
            }
            TerminalControls(isTyping: $isTyping, openPanel: $openPanel, shell: shell) {
                if isBrowsing {
                    browsing
                } else if !canType {
                    ended
                } else {
                    output
                        .tourAnchor(.shellOutput)
                }
            }
        }
        .firstRunTours(dueTours) { $0.markSeen() }
    }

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
                        .overlay(alignment: .bottomLeading) {
                            if canType, let cursor = terminal.cursor {
                                TerminalCursor(cursor: cursor, fontSize: fontSize, inset: 12)
                            }
                        }
                }
                Color.clear.frame(height: 1).id(Self.endMarker)
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { isTyping = true }
            // Deliberately not .defaultScrollAnchor(.bottom): it re-pins on every redraw, so a full-screen program like htop dragged the view back to the bottom. Follow output only until the user scrolls up.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let fromBottom = geometry.contentSize.height
                    - (geometry.contentOffset.y + geometry.containerSize.height)
                return fromBottom <= Self.bottomSlack
            } action: { _, atBottom in
                stickToBottom = atBottom
            }
            .onChange(of: terminal.output.count) { _, _ in
                guard stickToBottom || isTyping else { return }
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
                        // The keyboard takes height from the bottom, which is where the typing lands.
                        if isTyping { reader.scrollTo(Self.endMarker, anchor: .bottom) }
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
        let panel = SSHShellEndedPanel(
            terminal: terminal,
            signsInWithKey: model.signsInWithKey(terminal),
            act: { recovery in
                if recovery == .edit {
                    editHost(model.savedHost(for: terminal) ?? terminal.host)
                } else {
                    model.recover(terminal, with: recovery)
                }
            }
        )
        if terminal.output.isEmpty {
            panel.frame(maxHeight: .infinity)
        } else {
            log
            panel
        }
    }

    // MARK: - Input
}
