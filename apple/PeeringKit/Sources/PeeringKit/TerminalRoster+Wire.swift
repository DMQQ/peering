import Foundation
import RemoteCore

extension TerminalRoster {
    /// What one of the Mac's terminal events asks of the shells. Output and a finished command are not ``Event``s: see ``TerminalRoster``.
    public enum Step: Sendable, Equatable {
        case move(Event)
        case output(id: UUID, data: Data)
        case commandFinished(id: UUID, command: String?, duration: TimeInterval, exitStatus: Int32)
    }

    /// Nil for what the shells have no part in: the installed agents and every answer about files. Every wire case is spelled out, so a new one does not compile until it is given a home.
    /// - Parameter browserID: the file browser's own shell, which the phone holds without listing it.
    /// - Parameter exitFailure: what a shell that ended with this status shows, in the reader's language.
    public static func step(for event: TerminalEvent, browserID: UUID, exitFailure: (Int32) -> String) -> Step? {
        switch event {
        case .snapshot(let infos): .move(.listed(infos))
        case .created(let info): .move(.created(info))
        case .renamed(let info): .move(.renamed(info))
        case .attention(let id, let kind, let message): .move(.attention(id: id, kind: kind, message: message))
        case .exited(let id, let status): .move(.exited(id: id, status: status, failure: exitFailure(status)))
        case .closed(let id): .move(.closed(id: id))
        case .failed(let id, let message): .move(.failed(id: id, message: message, browserID: browserID))
        case .output(let id, let data): .output(id: id, data: data)
        case .commandFinished(let id, let command, let duration, let exitStatus):
            .commandFinished(id: id, command: command, duration: duration, exitStatus: exitStatus)
        case .agents, .fileMatches, .directory, .fileContents, .fileRange, .archiveReady, .transferFailure, .browseFailure,
             .wroteFile, .writeFailure, .fileOperationDone, .fileOperationFailure:
            nil
        }
    }

    /// The whole of a step on a roster held as one value, and what is left to do after it.
    public mutating func take(_ step: Step) -> [Effect] {
        switch step {
        case .move(let event):
            return handle(event)
        case .output(let id, let data):
            if let index = terminals.firstIndex(where: { $0.id == id }) { terminals[index].receive(data) }
            return []
        case .commandFinished(let id, let command, let duration, let exitStatus):
            return commandFinished(in: id, command: command, duration: duration, exitStatus: exitStatus)
        }
    }
}
