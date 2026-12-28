import Foundation
import PeeringKit
import RemoteCore

/// The one place a shell event's effects are performed. ``TerminalRoster`` decides what an event changes and what follows from it; this writes the change back and does what follows.
extension MacSession {
    var terminalRoster: TerminalRoster {
        TerminalRoster(
            terminals: terminals, selectedID: selectedTerminalID, newID: newTerminalID,
            pendingCreates: pendingTerminalCreates
        )
    }

    func handle(terminal event: TerminalRoster.Event) {
        var roster = terminalRoster
        let effects = roster.handle(event)
        adopt(roster)
        perform(terminal: effects)
    }

    /// Before any effect is performed: sending to a new shell looks it up in the list and marks it there.
    private func adopt(_ roster: TerminalRoster) {
        terminals = roster.terminals
        if roster.selectedID != selectedTerminalID { selectedTerminalID = roster.selectedID }
        if roster.newID != newTerminalID { newTerminalID = roster.newID }
        if roster.pendingCreates != pendingTerminalCreates { pendingTerminalCreates = roster.pendingCreates }
    }

    func perform(terminal effects: [TerminalRoster.Effect]) {
        for effect in effects {
            switch effect {
            case .note(let note): append(note: Self.text(of: note))
            case .announce(let announcement): announce(announcement)
            case .enter(let directory, let id): enter(directory, in: id)
            case .run(let command, let id): run(command, in: id)
            case .explainFailure(let id, let command, let exitStatus):
                explainFailure(in: id, command: command, exitStatus: exitStatus)
            case .forgetBrowsing(let id): forgetBrowsing(for: id)
            case .failPendingBrowsing(let id, let message): failPendingBrowsing(for: id, message: message)
            }
        }
    }

    /// As raw bytes, so the `cd` does not re-title the shell or land in the command history.
    private func enter(_ directory: String, in id: UUID) {
        TerminalFolders.record(directory, for: id)
        let line = ShellPath.changeDirectoryLine(to: directory, dialect: hostPlatform == .windows ? .powershell : .posix)
        sendTerminalBytes(Array(line.utf8), to: id)
    }

    /// Through ``sendTerminalInput(_:to:appendReturn:)``, so the tab is named after what it runs and the command lands in the history like any other.
    private func run(_ command: String, in id: UUID) {
        sendTerminalInput(command, to: id)
        if let agent = TerminalAgent.all.first(where: { $0.command == command }) {
            AgentHistory.attach(terminalID: id, toNewest: agent.id)
        }
    }

    /// A Mac with this phone's APNs token pushes the alert even while the control channel remains connected in Picture in Picture. A local banner is made only when there is no token to push to, or the same event would appear twice.
    private func announce(_ announcement: TerminalRoster.Announcement) {
        guard model.notifier.shouldAnnounceTerminal(hostPushesWhileConnected: hostPushesTerminalAlertsWhileConnected) else { return }
        let message = Self.text(of: announcement.note)
        let id = announcement.terminalID
        switch announcement.kind {
        case .needsAttention:
            model.notifier.terminalNeedsAttention(message, sessionID: id, name: announcement.terminalName, macName: hostName)
        case .finishedWork:
            model.notifier.terminalFinishedWork(message, sessionID: id, name: announcement.terminalName, macName: hostName)
        }
    }

    private func explainFailure(in id: UUID, command: String?, exitStatus: Int32) {
        guard let terminal = terminals.first(where: { $0.id == id }) else { return }
        TerminalAssistant.shared.explainFailure(of: terminal, command: command, exitStatus: exitStatus, platform: hostPlatform)
    }

    private static func text(of note: TerminalRoster.Note) -> String {
        switch note {
        case .opened(let name):
            return String(localized: "\(name) opened")
        case .said(let sentence):
            return sentence
        case .finished(let subject, let duration):
            let named = title(of: subject)
            return String(localized: "\(named) finished after \(TerminalCommandFinishDetector.spokenDuration(duration)).")
        case .exited(let status):
            return String(localized: "Terminal exited with status \(status)")
        case .closed(let known):
            let name = known ?? String(localized: "Terminal")
            return String(localized: "\(name) closed")
        case .failed(let message):
            return String(localized: "Terminal: \(message)")
        }
    }

    private static func title(of subject: TerminalRoster.FinishedSubject) -> String {
        switch subject {
        case .command(let command): "\u{201C}\(command)\u{201D}"
        case .terminal(let name): String(localized: "Terminal \u{201C}\(name)\u{201D}")
        case .unnamed: String(localized: "Terminal")
        }
    }
}
