import Foundation
import PeeringKit
import RemoteCore
import os

private let searchLog = Logger(subsystem: "pl.dmq.peering.host", category: "file-search")

extension TerminalSessionManager {
    static let maximumFileMatches = 30
    /// Far more than are sent on, since the noise is dropped after the index answers.
    private static let maximumIndexedPaths = 2_000
    private static let searchSeconds: TimeInterval = 4
    /// Room for every path that is kept, at well over the usual length of one.
    private static let maximumIndexedBytes = 1024 * 1024

    /// One line for the answers to leave in, so one that was the newest when it was checked cannot be overtaken by the next.
    private static let searchDelivery = DispatchQueue(label: "pl.dmq.peering.host.file-search")

    /// A newer query from the same phone supersedes this one: its `mdfind` is stopped and its answer is never sent.
    func search(id: UUID, query: String, clientID: String, sink: @escaping Sink) {
        let token = lock.withLock { searches.begin(for: clientID) }
        let isNewest: @Sendable () -> Bool = { [self] in lock.withLock { searches.isNewest(token, for: clientID) } }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            guard isNewest() else { return }
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let paths = Self.indexedPaths(named: query, under: home, isSuperseded: { !isNewest() })
            guard isNewest() else { return }
            let matches = FileSearchFilter.best(paths, home: home, query: query, limit: Self.maximumFileMatches).map { path in
                var isDirectory: ObjCBool = false
                FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                return RemoteFileMatch(path: path, isDirectory: isDirectory.boolValue)
            }
            Self.searchDelivery.async { [self] in
                guard lock.withLock({ searches.finish(token, for: clientID) }) else { return }
                sink(.fileMatches(sessionID: id, query: query, matches: matches))
            }
        }
    }

    /// Spotlight's own index, through `mdfind`. The query is one argument, so no shell reads it.
    /// Stopped at the byte cap or the clock, whichever comes first: a two-letter query can list most of the home folder.
    private static func indexedPaths(named query: String, under home: String, isSuperseded: @escaping @Sendable () -> Bool) -> [String] {
        guard query.count >= 2 else { return [] }
        guard let result = GroupProcess.run(
            executable: "/usr/bin/mdfind",
            arguments: ["-onlyin", home, "-name", query],
            directory: URL(fileURLWithPath: home),
            environment: ProcessInfo.processInfo.environment,
            outputLimit: maximumIndexedBytes,
            timeout: searchSeconds,
            shouldAbort: isSuperseded
        ) else {
            searchLog.error("file search could not start")
            return []
        }
        var paths = String(decoding: result.output, as: UTF8.self).split(separator: "\n")
        // Cut off mid-line, the last one is a fragment that names no file.
        if result.stopped || result.timedOut, result.output.last != 0x0A, !paths.isEmpty { paths.removeLast() }
        return paths.prefix(maximumIndexedPaths).map(String.init)
    }
}
