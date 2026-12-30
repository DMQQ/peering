import Foundation
import RemoteCore

extension TerminalRoster {
    /// Moves the roster and hands back what is left to do, in the order it is to be done.
    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .listed(let infos): return list(infos)
        case .created(let info): return open(info)
        case .renamed(let info): return rename(info)
        case .attention(let id, let kind, let message): return raise(kind, saying: message, on: id)
        case .exited(let id, let status, let failure): return end(id, status: status, failure: failure)
        case .closed(let id): return close(id)
        case .failed(let id, let message, let browserID): return fail(id, saying: message, browserID: browserID)
        }
    }

    /// Changes nothing here: a command that ended only has things to say.
    public func commandFinished(in id: UUID, command: String?, duration: TimeInterval, exitStatus: Int32) -> [Effect] {
        let terminal = terminals.first { $0.id == id }
        let subject: FinishedSubject = command.map { .command($0) } ?? terminal.map { .terminal(name: $0.name) } ?? .unnamed
        let note = Note.finished(subject, duration: duration)
        var effects: [Effect] = []
        if exitStatus != 0, terminal != nil {
            effects.append(.explainFailure(terminalID: id, command: command, exitStatus: exitStatus))
        }
        effects.append(.note(note))
        effects.append(.announce(Announcement(kind: .finishedWork, note: note, terminalID: id, terminalName: terminal?.name)))
        return effects
    }

    /// The output each shell had goes with the old entries and arrives again in the listing's replay. The shape of its screen must not go with it, since that replay is laid out on it. See ``RemoteTerminal/from(_:remembering:)``.
    private mutating func list(_ infos: [TerminalSessionInfo]) -> [Effect] {
        terminals = RemoteTerminal.from(infos, remembering: terminals)
        if selectedID == nil || !terminals.contains(where: { $0.id == selectedID }) {
            selectedID = terminals.first?.id
        }
        if !terminals.contains(where: { $0.id == newID }) { newID = nil }
        return []
    }

    /// The folder goes before the command, so the command runs in it.
    private mutating func open(_ info: TerminalSessionInfo) -> [Effect] {
        terminals.removeAll { $0.id == info.id }
        terminals.append(RemoteTerminal(info))
        selectedID = info.id
        newID = info.id
        var effects: [Effect] = [.note(.opened(name: info.name))]
        let asked = pendingCreates.answered()
        if let directory = asked?.directory { effects.append(.enter(directory: directory, terminalID: info.id)) }
        if let command = asked?.command { effects.append(.run(command: command, terminalID: info.id)) }
        return effects
    }

    private mutating func rename(_ info: TerminalSessionInfo) -> [Effect] {
        if let index = index(of: info.id) { terminals[index].name = info.name }
        return []
    }

    private mutating func raise(_ kind: TerminalAttentionKind, saying message: String, on id: UUID) -> [Effect] {
        let index = index(of: id)
        if let index { terminals[index].attention = kind }
        selectedID = id
        let name = index.map { terminals[$0].name }
        let note = Note.said(message)
        return [.note(note), .announce(Announcement(kind: .needsAttention, note: note, terminalID: id, terminalName: name))]
    }

    private mutating func end(_ id: UUID, status: Int32, failure: String) -> [Effect] {
        if let index = index(of: id) {
            terminals[index].isRunning = false
            terminals[index].failure = status == 0 ? nil : failure
        }
        return [.note(.exited(status: status))]
    }

    private mutating func close(_ id: UUID) -> [Effect] {
        let name = terminals.first { $0.id == id }?.name
        terminals.removeAll { $0.id == id }
        if selectedID == id { selectedID = terminals.first?.id }
        if newID == id { newID = nil }
        return [.forgetBrowsing(terminalID: id), .note(.closed(name: name))]
    }

    private mutating func fail(_ id: UUID?, saying message: String, browserID: UUID) -> [Effect] {
        var effects: [Effect] = []
        if let id {
            if let index = index(of: id) { terminals[index].failure = message }
            effects.append(.failPendingBrowsing(terminalID: id, message: message))
        }
        // What a shell that never arrived was asked for goes with it. Left queued, its folder and command would be given to whatever shell was opened next, at a moment and in a tab nobody chose.
        if TerminalCreateQueue.failureAnswersCreate(naming: id, known: Set(terminals.map(\.id)).union([browserID])) {
            _ = pendingCreates.answered()
        }
        effects.append(.note(.failed(message: message)))
        return effects
    }

    private func index(of id: UUID) -> Int? {
        terminals.firstIndex { $0.id == id }
    }
}
