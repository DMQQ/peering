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

    let lock = NSLock()
    var sessions: [UUID: Session] = [:]
    /// Where each client's shells send what they say, by the connection that asked. Guarded by ``lock``.
    var sinks = ClientSinks<UUID, Sink>()
    var writes: [WriteKey: PendingWrite] = [:]
    /// Bytes accepted from the network and not yet on disk. Guarded by ``lock``.
    var queuedWriteBytes = QueuedByteBudget()
    /// Guarded by ``lock``.
    var idleSweepTimer: DispatchSourceTimer?
    /// The zips each client asked for, removed when it leaves. Guarded by ``lock``.
    var archiveDirectories: [String: [URL]] = [:]

    /// The file-browsing scopes that are not shells, by the id the phone made for each.
    var browsers = BrowseScopes(limit: TerminalSessionManager.maximumBrowsersPerClient)
    /// More than a phone uses, so a bug that opens a scope per request is caught.
    static let maximumBrowsersPerClient = 4
    /// The file search each client is waiting on. Guarded by ``lock``.
    var searches = LatestRequest<String>()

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

    static let maximumHistoryBytes = 512 * 1024
    static let historySlackBytes = 64 * 1024
    static let exitedHistoryBytes = 8 * 1024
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

    /// - Parameter connection: the connection the request came on, which `sink` answers through.
    func handle(clientID: String, connection: UUID, request: TerminalRequest, sink: @escaping Sink) {
        guard !clientID.isEmpty else {
            sink(.failed(sessionID: nil, message: "The authenticated device has no identity."))
            return
        }
        lock.withLock { sinks.asked(connection, of: clientID, sink: sink) }

        switch request {
        case .agents:
            Self.probeAgents { sink(.agents(installed: $0)) }

        case .list:
            let snapshot = lock.withLock {
                sessions.values.filter { $0.ownerClientID == clientID }.map(\.info).sorted { $0.name < $1.name }
            }
            sink(.snapshot(snapshot))
            for info in snapshot {
                let history = lock.withLock {
                    sessions[info.id]?.ownerClientID == clientID ? sessions[info.id]?.history ?? Data() : Data()
                }
                if !history.isEmpty { sink(.output(sessionID: info.id, data: history)) }
            }

        case .create:
            let count = lock.withLock { sessions.values.filter { $0.ownerClientID == clientID && $0.isRunning }.count }
            guard count < Self.maximumSessionsPerClient else {
                sink(.failed(sessionID: nil, message: "Terminal session limit reached."))
                return
            }
            create(ownerClientID: clientID, sink: sink)

        case .rename(let id, let name):
            rename(id: id, ownerClientID: clientID, to: name, isManual: true)

        case .retitle(let id, let command):
            rename(id: id, ownerClientID: clientID, to: command, isManual: false)

        case .input(let id, let data):
            guard data.count <= 64 * 1024 else {
                sink(.failed(sessionID: id, message: "Terminal input was too large."))
                return
            }
            guard let session = liveSession(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            lock.withLock { session.attentionDetector.userDidRespond() }
            do { try session.master.write(contentsOf: data) }
            catch { sink(.failed(sessionID: id, message: "Could not write to the terminal.")) }

        case .searchFiles(let id, let query):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            search(id: id, query: query, clientID: clientID, sink: sink)

        case .startBrowser(let id):
            lock.withLock { browsers.open(id, for: clientID) }

        case .listDirectory(let id, let path):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            list(id: id, requested: path, sink: sink)

        case .readFile(let id, let path):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            read(id: id, path: path, sink: sink)

        case .readRange(let id, let path, let offset):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            readRange(id: id, path: path, offset: offset, sink: sink)

        case .archiveFolder(let id, let path):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            archiveFolder(id: id, path: path, ownerClientID: clientID, sink: sink)

        case .beginWrite(let id, let path, let totalBytes, let md5):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            beginWrite(id: id, path: path, totalBytes: totalBytes, md5: md5, ownerClientID: clientID, sink: sink)

        case .writeChunk(let id, let path, let data, let isLast):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            write(
                id: id,
                path: path,
                data: data,
                isLast: isLast,
                ownerClientID: clientID,
                sink: sink
            )

        case .changeFile(let id, let operation):
            guard canBrowse(id, ownerClientID: clientID) else {
                sink(.failed(sessionID: id, message: "That terminal is no longer running."))
                return
            }
            change(id: id, operation: operation, sink: sink)

        case .resize(let id, let columns, let rows):
            guard columns > 0, rows > 0,
                  let session = lock.withLock({ sessions[id] }),
                  session.ownerClientID == clientID else { return }
            var size = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)
            guard ioctl(session.master.fileDescriptor, TIOCSWINSZ, &size) != -1 else {
                terminalLog.error("could not resize terminal \(id.uuidString, privacy: .public)")
                return
            }
            // A client replaying this shell's history needs the grid those bytes were drawn for.
            lock.withLock {
                session.columns = Int(columns)
                session.rows = Int(rows)
            }

        case .close(let id):
            close(id: id, ownerClientID: clientID)

        case .registerPushToken(let tokenData):
            // Empty means forget me. Stored nil rather than "", which the push path would send to APNs.
            let hex = tokenData.isEmpty
                ? nil
                : tokenData.map { String(format: "%02x", $0) }.joined()
            PushTokenStore.shared.set(hex, for: clientID)
            terminalLog.notice("a phone \(hex == nil ? "asked to be forgotten" : "registered a push token", privacy: .public)")
        }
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
            let mine = writes.values.filter { $0.ownerClientID == clientID }
            writes = writes.filter { $0.value.ownerClientID != clientID }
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
