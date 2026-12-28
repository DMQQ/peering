import Foundation

/// The folders asked for through each shell and not answered yet, what the last ask for each failed with, and the folder each browser is on.
public struct RemoteBrowseLedger: Equatable, Sendable {
    public var pending: Set<RemoteDirectoryKey>
    public var failures: [RemoteDirectoryKey: String]
    public var paths: [UUID: String]

    public init(pending: Set<RemoteDirectoryKey> = [], failures: [RemoteDirectoryKey: String] = [:], paths: [UUID: String] = [:]) {
        self.pending = pending
        self.failures = failures
        self.paths = paths
    }

    /// The one answer that can move a browser: its first request names no path, and this is where the Mac's home folder becomes a path the next request can name. Every other answer is to a folder already settled on.
    public mutating func listed(_ path: String, through id: UUID) {
        settle(RemoteDirectoryKey(terminalID: id, path: path))
        if paths[id] == nil { paths[id] = path }
        settle(RemoteDirectoryKey(terminalID: id, path: nil))
    }

    /// Filed under the request that named no path only while that request is outstanding: a folder that fails to open later must not land on the home listing's entry as well.
    public mutating func failed(_ path: String, through id: UUID, saying message: String) {
        let key = RemoteDirectoryKey(terminalID: id, path: path)
        pending.remove(key)
        failures[key] = message
        let unresolved = RemoteDirectoryKey(terminalID: id, path: nil)
        if pending.remove(unresolved) != nil { failures[unresolved] = message }
    }

    private mutating func settle(_ key: RemoteDirectoryKey) {
        pending.remove(key)
        failures.removeValue(forKey: key)
    }
}
