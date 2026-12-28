import PeeringKit
import RemoteCore
import SwiftUI

extension MacSession {
    func refreshTerminalCards() {
        terminalCardsTask?.cancel()
        terminalCardsTask = nil
        let cards = terminals.map(TerminalCardDigest.init)
        if cards != terminalCards { terminalCards = cards }
    }

    func scheduleTerminalCards() {
        guard terminalCardsTask == nil else { return }
        terminalCardsTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            self?.refreshTerminalCards()
        }
    }

    /// Each list of cases is spelled out here and in ``apply(terminalFile:)``, so a new wire case compiles in neither until it is given a home.
    func apply(terminal event: TerminalEvent) {
        let event = HostWireText.localized(event)
        defer {
            if case .output = event { scheduleTerminalCards() } else { refreshTerminalCards() }
        }
        switch event {
        case .agents(let installed):
            rememberInstalledAgents(installed)
        case .output(let id, let data):
            receiveTerminalOutput(data, from: id)
        case .snapshot(let infos):
            handle(terminal: .listed(infos))
        case .created(let info):
            handle(terminal: .created(info))
        case .renamed(let info):
            handle(terminal: .renamed(info))
        case .attention(let id, let kind, let message):
            handle(terminal: .attention(id: id, kind: kind, message: message))
        case .commandFinished(let id, let command, let duration, let exitStatus):
            perform(terminal: terminalRoster.commandFinished(in: id, command: command, duration: duration, exitStatus: exitStatus))
        case .exited(let id, let status):
            handle(terminal: .exited(id: id, status: status, failure: String(localized: "Exited with status \(status)")))
        case .closed(let id):
            handle(terminal: .closed(id: id))
        case .failed(let id, let message):
            Analytics.terminalFailed(stage: id == nil ? .start : .stream)
            handle(terminal: .failed(id: id, message: message, browserID: browserID))
        case .fileMatches, .directory, .fileRange, .archiveReady, .transferFailure, .browseFailure, .fileContents,
             .wroteFile, .writeFailure, .fileOperationDone, .fileOperationFailure:
            apply(terminalFile: event)
        }
        publishWork()
    }

    private func rememberInstalledAgents(_ installed: [String]) {
        installedAgents = Set(installed)
        if let hostName { UserDefaults.standard.set(installed, forKey: Self.installedAgentsKey(hostName)) }
    }

    /// Appended in place and not through the roster: see ``TerminalRoster``.
    private func receiveTerminalOutput(_ data: Data, from id: UUID) {
        guard let index = terminals.firstIndex(where: { $0.id == id }) else { return }
        forgetUnknownCommand(data)
        #if DEBUG
        TerminalTrace.write(["k": "d", "id": id.uuidString, "h": data.map { String(format: "%02x", $0) }.joined()])
        #endif
        terminals[index].receive(data)
    }
}
