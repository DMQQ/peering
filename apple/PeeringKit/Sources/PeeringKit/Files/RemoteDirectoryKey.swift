import Foundation

/// The path is the one that was asked for, not the one that came back, so a browser's first request, which names no path and is answered with the home folder of the machine behind the shell, has an entry of its own while it is outstanding.
public struct RemoteDirectoryKey: Hashable, Sendable {
    public let terminalID: UUID
    public let path: String?

    public init(terminalID: UUID, path: String?) {
        self.terminalID = terminalID
        self.path = path
    }
}
