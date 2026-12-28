import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// Conversations written to a moment ago on the Mac: a terminal there probably has them open, so they sit with the chats in use and not with the past.
    private var activeOnMac: [AgentResumableSession] {
        (model.resumableSessions ?? []).filter(\.mayBeOpenElsewhere)
    }

    /// Conversations found on the Mac and chats stopped here, newest first. Nothing is remembered on the phone, so the list never shows entries the Mac is about to replace.
    private var historyEntries: [HistoryEntry] {
        let onMac = (model.resumableSessions ?? [])
            .filter { !$0.mayBeOpenElsewhere }
            .map { (date: $0.modifiedAt, entry: macEntry($0)) }
        let paused = model.agentCards.filter(\.isPaused).map { (date: $0.pausedAt, entry: pausedEntry($0)) }
        return (onMac + paused)
            .sorted { $0.date > $1.date }
            .prefix(SessionModel.terminalHistoryLimit)
            .map(\.entry)
    }

    @ViewBuilder
    var activeOnMacSection: some View {
        let sessions = activeOnMac
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Controls.sectionLabel(String(localized: "Active on your Mac"), systemImage: "laptopcomputer")
                LazyVGrid(columns: hubTileColumns, spacing: 12) {
                    ForEach(sessions.map(macEntry)) { entry in
                        HistoryEntryCard(entry: entry, symbol: "laptopcomputer", run: entry.run)
                    }
                }
            }
            .padding(.top, 20)
        }
    }

    @ViewBuilder
    var historySection: some View {
        let all = historyEntries
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Controls.sectionLabel(String(localized: "History"), systemImage: "clock.arrow.circlepath")
                HistoryFolderCard(entries: all) { showsHistory = true }
            }
            .sheet(isPresented: $showsHistory) { HistoryFolderSheet(entries: all).formSheetBackground() }
            .padding(.top, 20)
        } else if activeOnMac.isEmpty, model.resumableSessions?.isEmpty == true {
            Text("No Claude conversations found on your Mac. Chats from your Desktop, Documents or Downloads only show up once Peering is allowed there: on the Mac, open System Settings, Privacy & Security, Files and Folders.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 20)
        }
    }

    private func macEntry(_ session: AgentResumableSession) -> HistoryEntry {
        HistoryEntry(
            id: session.id,
            symbol: "sparkles",
            title: session.title,
            detail: (session.directory as NSString).lastPathComponent,
            date: session.modifiedAt,
            isLive: false,
            isEnabled: true,
            confirmation: session.mayBeOpenElsewhere ? HistoryConfirmation(
                title: "This conversation may be open on your Mac",
                message: "It was written to a moment ago. If a terminal still has it open, both would add to the same conversation.",
                proceed: "Continue here anyway"
            ) : nil,
            peek: { AnyView(ResumableChatPeek(conversation: session).environment(model)) }
        ) {
            model.resumeAgentSession(session)
        }
    }

    private func pausedEntry(_ card: AgentCardDigest) -> HistoryEntry {
        let folder = (card.directory as NSString).lastPathComponent
        return HistoryEntry(
            id: card.id.uuidString,
            symbol: TerminalAgent.all.first { $0.id == card.agentID }?.symbol ?? "sparkles",
            title: card.title,
            detail: folder,
            date: card.pausedAt,
            isLive: false,
            isEnabled: true,
            peek: {
                AnyView(AgentChatPeek(title: card.title, directory: card.directory, session: model.agentSessions.first { $0.id == card.id }).environment(model))
            }
        ) {
            model.selectedAgentSessionID = card.id
            path.append(.chat(card.id))
        }
    }

    /// The folders new terminals were started in, newest first, each one a tap from a new terminal there.
    @ViewBuilder
    var terminalHistorySection: some View {
        let _ = terminalHistoryRevision
        let all = AgentFolderHistory.load().filter { $0.agentID == AgentFolderHistory.terminalAgentID }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Controls.sectionLabel(String(localized: "History"), systemImage: "clock.arrow.circlepath")
                    Spacer(minLength: 8)
                    ClearTerminalHistoryButton {
                        AgentFolderHistory.clear(agentID: AgentFolderHistory.terminalAgentID)
                        terminalHistoryRevision += 1
                    }
                }
                HistoryFolderCard(entries: all.prefix(AgentFolderHistory.limit).map(terminalEntry)) { showsTerminalHistory = true }
            }
            .sheet(isPresented: $showsTerminalHistory) {
                HistoryFolderSheet(entries: all.prefix(AgentFolderHistory.limit).map(terminalEntry))
                    .formSheetBackground()
            }
            .padding(.top, 20)
        }
    }

    private func terminalEntry(_ folder: AgentFolderHistory.Entry) -> HistoryEntry {
        HistoryEntry(
            id: folder.path,
            symbol: "terminal",
            title: AgentFolderPath.name(of: folder.path),
            detail: AgentFolderPath.display(folder.path, home: model.agentPicker.startPath),
            date: folder.date,
            isLive: false,
            isEnabled: true,
            peek: {
                let running = model.terminalCards.first { $0.isRunning && TerminalFolders.folder(for: $0.id) == folder.path }
                if let running { return AnyView(TerminalPeek(terminal: running)) }
                return AnyView(HistoryInfoPeek(
                    symbol: "terminal", title: AgentFolderPath.name(of: folder.path),
                    detail: AgentFolderPath.display(folder.path, home: model.agentPicker.startPath), date: folder.date
                ))
            }
        ) {
            AgentFolderHistory.record(directory: folder.path, agentID: AgentFolderHistory.terminalAgentID, macName: model.hostName)
            model.createTerminal(inDirectory: folder.path)
        }
    }
}

/// Asks first: the list is the only record of where terminals were opened, and one tap used to empty it.
private struct ClearTerminalHistoryButton: View {
    let clear: () -> Void

    @State private var confirmsClear = false

    var body: some View {
        Button { confirmsClear = true } label: {
            Text("Clear").minimumHitArea()
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .confirmationDialog("Clear the terminal history?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive, action: clear)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This device forgets the folders you opened terminals in. Nothing on your Mac is changed.")
        }
    }
}
