import Foundation
import RemoteCore

/// The shells one Mac has told this phone of, which is in front, and what each new one was asked for. What the Mac says about a shell moves it here and comes back as what is left to do.
///
/// Not `Sendable`: a ``RemoteTerminal`` carries its screen's feed, which is a class. Output is not an event here, because it is appended in place on the terminal (``RemoteTerminal/receive(_:limit:slack:)``) and a roster copied for every chunk would copy that shell's whole history with it.
public struct TerminalRoster {
    public var terminals: [RemoteTerminal]
    public var selectedID: UUID?
    /// The shell the last create was answered with, left for the panel to take.
    public var newID: UUID?
    public var pendingCreates: TerminalCreateQueue

    public init(
        terminals: [RemoteTerminal] = [], selectedID: UUID? = nil, newID: UUID? = nil,
        pendingCreates: TerminalCreateQueue = TerminalCreateQueue()
    ) {
        self.terminals = terminals
        self.selectedID = selectedID
        self.newID = newID
        self.pendingCreates = pendingCreates
    }

    public enum Event: Sendable, Equatable {
        /// The Mac's whole list. Each shell's history follows it as output.
        case listed([TerminalSessionInfo])
        case created(TerminalSessionInfo)
        case renamed(TerminalSessionInfo)
        case attention(id: UUID, kind: TerminalAttentionKind, message: String)
        /// `failure` is what a shell that ended badly shows, in the reader's language.
        case exited(id: UUID, status: Int32, failure: String)
        case closed(id: UUID)
        /// `browserID` is the file browser's own shell, which the phone holds without listing it.
        case failed(id: UUID?, message: String, browserID: UUID)
    }

    public enum Effect: Sendable, Equatable {
        case note(Note)
        case announce(Announcement)
        /// Sent to a new shell as its first line.
        case enter(directory: String, terminalID: UUID)
        case run(command: String, terminalID: UUID)
        case explainFailure(terminalID: UUID, command: String?, exitStatus: Int32)
        case forgetBrowsing(terminalID: UUID)
        case failPendingBrowsing(terminalID: UUID, message: String)
    }

    /// A line for the session's log, left as its parts for the app to word in the reader's language.
    public enum Note: Sendable, Equatable {
        case opened(name: String)
        /// The Mac's own sentence.
        case said(String)
        case finished(FinishedSubject, duration: TimeInterval)
        case exited(status: Int32)
        case closed(name: String?)
        case failed(message: String)
    }

    /// What a finished command is called: by itself, else by its shell, else by nothing.
    public enum FinishedSubject: Sendable, Equatable {
        case command(String)
        case terminal(name: String)
        case unnamed
    }

    /// A banner or notification, worded as its note is.
    public struct Announcement: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            case needsAttention
            case finishedWork
        }

        public let kind: Kind
        public let note: Note
        public let terminalID: UUID
        public let terminalName: String?

        public init(kind: Kind, note: Note, terminalID: UUID, terminalName: String?) {
            self.kind = kind
            self.note = note
            self.terminalID = terminalID
            self.terminalName = terminalName
        }
    }
}
