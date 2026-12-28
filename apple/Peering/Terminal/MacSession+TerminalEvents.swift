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

    /// ``TerminalRoster/step(for:browserID:exitFailure:)`` says which events are the shells'; the rest are the installed agents and the answers about files.
    func apply(terminal event: TerminalEvent) {
        let event = HostWireText.localized(event)
        defer {
            if case .output = event { scheduleTerminalCards() } else { refreshTerminalCards() }
        }
        if case .failed(let id, _) = event { Analytics.terminalFailed(stage: id == nil ? .start : .stream) }
        let step = TerminalRoster.step(for: event, browserID: browserID) { String(localized: "Exited with status \($0)") }
        switch step {
        case .move(let rosterEvent):
            handle(terminal: rosterEvent)
        case .output(let id, let data):
            receiveTerminalOutput(data, from: id)
        case .commandFinished(let id, let command, let duration, let exitStatus):
            perform(terminal: terminalRoster.commandFinished(in: id, command: command, duration: duration, exitStatus: exitStatus))
        case nil:
            if case .agents(let installed) = event { rememberInstalledAgents(installed) } else { apply(terminalFile: event) }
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
