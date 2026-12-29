import PeeringKit
import RemoteCore
import SwiftUI
import os

private let filesLog = Logger(subsystem: "pl.dmq.peering", category: "files")

/// Asking the Mac for a folder, and giving up on one that is never answered.
extension MacSession {
    /// Longer than the Mac's own 15 seconds, so its answer about a drive that hangs arrives first.
    private static let listingPatience: Duration = .seconds(20)

    var pendingDirectories: Set<RemoteDirectoryKey> {
        get { Set(directoryAsks.keys) }
        set { directoryAsks = directoryAsks.filter { newValue.contains($0.key) } }
    }

    func listDirectory(_ path: String?, sessionID id: UUID) {
#if DEBUG
        if AgentSeed.wantsFakeMac { return answerSeededListing(path, sessionID: id) }
#endif
        let key = RemoteDirectoryKey(terminalID: id, path: path)
        let asked = MonotonicStamp()
        directoryAsks[key] = asked
        browseFailures.removeValue(forKey: key)
        wire?.sendTerminal(.listDirectory(sessionID: id, path: path))
        Task { [weak self] in
            try? await Task.sleep(for: Self.listingPatience)
            self?.giveUpListing(key, asked: asked)
        }
    }

    /// Nothing answers a request lost with its connection, and the page waited on it for good.
    private func giveUpListing(_ key: RemoteDirectoryKey, asked: MonotonicStamp) {
        guard directoryAsks[key] == asked else { return }
        filesLog.error("(\(self.logTag, privacy: .public)) a folder was never answered, given up on after 20 s")
        directoryAsks.removeValue(forKey: key)
        browseFailures[key] = String(localized: "The Mac did not answer in time. Check that it is awake and that Peering is open on it, then try again.")
    }

    /// Before the answer settles the ask. No folder names: the log leaves the phone.
    func logListing(_ path: String, through id: UUID, outcome: String) {
        let ask = directoryAsks[RemoteDirectoryKey(terminalID: id, path: path)] ?? directoryAsks[RemoteDirectoryKey(terminalID: id, path: nil)]
        let wait = ask.map { "\(Int($0.elapsedSeconds() * 1000)) ms" } ?? "unasked"
        filesLog.notice("(\(self.logTag, privacy: .public)) folder \(outcome, privacy: .public) after \(wait, privacy: .public)")
    }

    /// What the page says about a folder that is slow to open.
    func waitingHint(_ path: String?, sessionID id: UUID) -> String {
        let read = directories.keys.filter { $0.terminalID == id }.compactMap(\.path)
        switch FolderWait(path: path, home: AgentFolderPath.userHome(containing: path), alreadyRead: read) {
        case .mayNeedPermission:
            return String(localized: "The connection may be slow, or your Mac may be asking whether Peering can open this folder. If you see that question on the Mac, choose Allow.")
        case .slow:
            return String(localized: "This is taking longer than usual. The connection to your Mac may be slow.")
        }
    }
}
