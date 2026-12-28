import Darwin
import Foundation
import PeeringKit
import RemoteCore
import os

let terminalLog = Logger(subsystem: "pl.dmq.peering.host", category: "terminal")

final class TerminalSessionManager: @unchecked Sendable {
    typealias Sink = @Sendable (TerminalEvent) -> Void

    /// The one queue every write's disk work happens on.
    static let writeIO = DispatchQueue(
        label: "pl.dmq.peering.host.write",
        qos: .userInitiated
    )

    /// Guards every stored property below it down to ``searches``, and each ``Session``'s mutable properties.
    let lock = NSLock()
    /// Guarded by ``lock``.
    var sessions: [UUID: Session] = [:]
    /// Where each client's shells send what they say, by the connection that asked. Guarded by ``lock``.
    var sinks = ClientSinks<UUID, Sink>()
    /// The files being sent to this Mac, and the bytes accepted from the network and not yet on disk. Guarded by ``lock``.
    var uploads = UploadLedger<WriteKey, PendingWrite>()
    /// Guarded by ``lock``.
    var idleSweepTimer: DispatchSourceTimer?
    /// The zips each client asked for, removed when it leaves. Guarded by ``lock``.
    var archiveDirectories: [String: [URL]] = [:]

    /// The file-browsing scopes that are not shells, by the id the phone made for each. Guarded by ``lock``.
    var browsers = BrowseScopes(limit: TerminalSessionManager.maximumBrowsersPerClient)
    /// More than a phone uses, so a bug that opens a scope per request is caught.
    static let maximumBrowsersPerClient = 4
    /// The file search each client is waiting on. Guarded by ``lock``.
    var searches = LatestRequest<String>()

    /// Set once before any phone connects, like ``presence``, and read without a lock after that.
    var onPushNeeded: (@Sendable (String, String, String) -> Void)?

    /// Where a phone is, so a push goes to one that is away or backgrounded. Set once before any phone connects.
    var presence: (@Sendable (String) -> PhonePresence)?

    /// The tokens of phones that are not looking at the app: no connection, or one that left the foreground.
    func allPushTokens() -> [String] {
        let presence = presence
        return PushTokenStore.shared.pushableTokens(presence: { presence?($0) ?? .gone }).compactMap { clientID, token in
            PushPolicy.shouldPush(presence: presence?(clientID) ?? .gone, hasToken: true) ? token : nil
        }
    }

    /// A phone's token if it may be pushed to at all: connected, or seen in the last day. See ``PushTokenBook``.
    func pushableToken(for clientID: String) -> String? {
        PushTokenStore.shared.pushableToken(for: clientID, presence: presence?(clientID) ?? .gone)
    }

    /// A phone's session began: its token is alive as long as it stays connected, and a day after it ends.
    func connected(clientID: String) {
        PushTokenStore.shared.seen(clientID: clientID)
    }

    static let maximumSessionsPerClient = 10

    static let maximumWriteBytes = 2 * 1_073_741_824
    static let writeChunkBytes = 32 * 1024

    static let maximumPreviewBytes = 128 * 1024
    /// How much of a *picture* a preview shows.
    static let maximumImagePreviewBytes = 8 * 1024 * 1024
    /// Inside the control channel's 64 KB, and small enough not to hold up a keystroke.
    static let previewChunkBytes = 32 * 1024
    static let binaryProbeBytes = RemoteFileKind.probeBytes

    init() {
        // Off the caller's thread: a folder with many leftovers is slow to clear and nothing waits for it.
        DispatchQueue.global(qos: .utility).async {
            Self.removeAllArchives()
            Self.sweepStagingFilesAtLaunch()
        }
    }

    deinit {
        terminateAllForQuit()
    }

    /// Quit closes each pty master and nothing more, which `script` and an interactive shell both outlive, and deinit does not run at exit.
    func terminateAllForQuit() {
        let running = lock.withLock { sessions.values.filter(\.isRunning).map(\.process) }
        // A shell still being created is in the table before it is launched, and terminating a Process never launched raises.
        for process in running where process.isRunning { process.terminate() }
    }

    func liveSession(_ id: UUID, ownerClientID: String) -> Session? {
        lock.withLock {
            guard let session = sessions[id],
                  session.ownerClientID == ownerClientID,
                  session.isRunning else { return nil }
            return session
        }
    }

    /// Whether this client may browse through this id: a shell of its own that is still running,
    /// or a browsing scope it opened with ``TerminalRequest/startBrowser(id:)``.
    func canBrowse(_ id: UUID, ownerClientID: String) -> Bool {
        if liveSession(id, ownerClientID: ownerClientID) != nil { return true }
        return lock.withLock { browsers.allows(id, for: ownerClientID) }
    }

    /// One connection of a client has gone, and the client may have another: its shells stop sending through the one that went.
    func connectionEnded(_ connection: UUID, clientID: String) {
        lock.withLock { sinks.connectionEnded(connection, of: clientID) }
    }

    func disconnect(clientID: String) {
        PushTokenStore.shared.seen(clientID: clientID)
        // An unfinished transfer cannot be resumed: the client that would claim it has gone.
        let abandoned = lock.withLock { () -> [PendingWrite] in
            let mine = uploads.abandonAll { _, pending in pending.ownerClientID == clientID }
            browsers.close(for: clientID)
            searches.cancel(for: clientID)
            sinks.clientGone(clientID)
            return mine
        }
        // A connection that died while backed up never reports catching up: its shells would stay blocked on their own output, with nothing read into the history either.
        setOutputPaused(false, clientID: clientID)
        removeArchives(for: clientID)
        // Scratch files are deleted, not dropped, or failed uploads litter the folder. On the write
        // queue, so removal lands after any append still in flight.
        for pending in abandoned {
            Self.writeIO.async { pending.discard() }
        }
    }
}
