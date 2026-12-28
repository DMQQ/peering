import Foundation
import RemoteCore

/// The folder picker for a new chat, as the Mac's answers leave it. An answer is taken for the folder being waited on whichever path it names.
public struct AgentPickerState: Sendable {
    public var path: String?
    /// The first folder the Mac listed, which is as far up as the picker goes.
    public var startPath: String?
    public var entries: [RemoteDirectoryEntry]
    public var isLoading: Bool
    public var failure: String?
    /// Why the Mac is slow to answer, while the request is still outstanding.
    public var waitingNote: String?

    public init(
        path: String? = nil, startPath: String? = nil, entries: [RemoteDirectoryEntry] = [], isLoading: Bool = false,
        failure: String? = nil, waitingNote: String? = nil
    ) {
        self.path = path
        self.startPath = startPath
        self.entries = entries
        self.isLoading = isLoading
        self.failure = failure
        self.waitingNote = waitingNote
    }

    public mutating func show(_ entries: [RemoteDirectoryEntry], at path: String) {
        self = AgentPickerState(path: path, startPath: startPath ?? path, entries: entries)
    }

    public mutating func wait(saying message: String) {
        waitingNote = message
    }

    public mutating func fail(saying message: String) {
        isLoading = false
        waitingNote = nil
        failure = message
    }
}
