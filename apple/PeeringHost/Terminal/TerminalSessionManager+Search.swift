import Foundation
import PeeringKit
import RemoteCore
import os

private let searchLog = Logger(subsystem: "pl.dmq.peering.host", category: "file-search")

extension TerminalSessionManager {
    static let maximumFileMatches = 30
    /// Far more than are sent on, since the noise is dropped after the index answers.
    private static let maximumIndexedPaths = 2_000
    private static let searchSeconds = 4

    func search(id: UUID, query: String, sink: @escaping Sink) {
        DispatchQueue.global(qos: .userInitiated).async {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let paths = Self.indexedPaths(named: query, under: home)
            let matches = FileSearchFilter.best(paths, home: home, query: query, limit: Self.maximumFileMatches).map { path in
                var isDirectory: ObjCBool = false
                FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                return RemoteFileMatch(path: path, isDirectory: isDirectory.boolValue)
            }
            sink(.fileMatches(sessionID: id, query: query, matches: matches))
        }
    }

    /// Spotlight's own index, through `mdfind`. The query is one argument, so no shell reads it.
    private static func indexedPaths(named query: String, under home: String) -> [String] {
        guard query.count >= 2 else { return [] }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        process.arguments = ["-onlyin", home, "-name", query]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            searchLog.error("file search could not start: \(error.localizedDescription, privacy: .public)")
            return []
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(searchSeconds)) {
            if process.isRunning { process.terminate() }
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
            .split(separator: "\n").prefix(maximumIndexedPaths).map(String.init)
    }
}
