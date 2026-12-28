import Darwin
import Foundation
import PeeringKit
import RemoteCore
import os

/// What a phone asks of the terminals, each request handed to the part that answers it.
extension TerminalSessionManager {
    /// - Parameter connection: the connection the request came on, which `sink` answers through.
    func handle(clientID: String, connection: UUID, request: TerminalRequest, sink: @escaping Sink) {
        guard !clientID.isEmpty else {
            sink(.failed(sessionID: nil, message: "The authenticated device has no identity."))
            return
        }
        lock.withLock { sinks.asked(connection, of: clientID, sink: sink) }

        switch TerminalRequestRoute(request) {
        case .shells(let own):
            answer(own, clientID: clientID, sink: sink)
        case .files(let scope, let own):
            guard canBrowse(scope, ownerClientID: clientID) else {
                sink(.failed(sessionID: scope, message: "That terminal is no longer running."))
                return
            }
            answer(own, scope: scope, clientID: clientID, sink: sink)
        case .device(let own):
            answer(own, clientID: clientID, sink: sink)
        }
    }

    private func answer(_ request: TerminalRequestRoute.ShellRequest, clientID: String, sink: @escaping Sink) {
        switch request {
        case .list: listShells(of: clientID, sink: sink)
        case .create: createWithinLimit(for: clientID, sink: sink)
        case .input(let id, let data): sendInput(data, to: id, clientID: clientID, sink: sink)
        case .resize(let id, let columns, let rows): resize(id, columns: columns, rows: rows, clientID: clientID)
        case .rename(let id, let name): rename(id: id, ownerClientID: clientID, to: name, isManual: true)
        case .retitle(let id, let command): rename(id: id, ownerClientID: clientID, to: command, isManual: false)
        case .close(let id): close(id: id, ownerClientID: clientID)
        }
    }

    /// The caller has checked that `id` is a shell or a browsing scope of this client.
    private func answer(_ request: TerminalRequestRoute.FileRequest, scope id: UUID, clientID: String, sink: @escaping Sink) {
        switch request {
        case .search(let query): search(id: id, query: query, clientID: clientID, sink: sink)
        case .list(let path): list(id: id, requested: path, sink: sink)
        case .read(let path): read(id: id, path: path, sink: sink)
        case .readRange(let path, let offset): readRange(id: id, path: path, offset: offset, sink: sink)
        case .archive(let path): archiveFolder(id: id, path: path, ownerClientID: clientID, sink: sink)
        case .beginWrite(let path, let totalBytes, let md5):
            beginWrite(id: id, path: path, totalBytes: totalBytes, md5: md5, ownerClientID: clientID, sink: sink)
        case .writeChunk(let path, let data, let isLast): write(id: id, path: path, data: data, isLast: isLast, sink: sink)
        case .change(let operation): change(id: id, operation: operation, sink: sink)
        }
    }

    private func answer(_ request: TerminalRequestRoute.DeviceRequest, clientID: String, sink: @escaping Sink) {
        switch request {
        case .agents: Self.probeAgents { sink(.agents(installed: $0)) }
        case .startBrowser(let id): lock.withLock { browsers.open(id, for: clientID) }
        case .registerPushToken(let token): registerPushToken(token, for: clientID)
        }
    }

    /// The client's shells, then what each has said so far, so the phone can draw their screens again.
    private func listShells(of clientID: String, sink: Sink) {
        let snapshot = lock.withLock {
            sessions.values.filter { $0.ownerClientID == clientID }.map(\.info).sorted { $0.name < $1.name }
        }
        sink(.snapshot(snapshot))
        for info in snapshot {
            let history = lock.withLock {
                sessions[info.id]?.ownerClientID == clientID ? sessions[info.id]?.history.bytes ?? Data() : Data()
            }
            if !history.isEmpty { sink(.output(sessionID: info.id, data: history)) }
        }
    }

    private func createWithinLimit(for clientID: String, sink: @escaping Sink) {
        let count = lock.withLock { sessions.values.filter { $0.ownerClientID == clientID && $0.isRunning }.count }
        guard count < Self.maximumSessionsPerClient else {
            sink(.failed(sessionID: nil, message: "Terminal session limit reached."))
            return
        }
        create(ownerClientID: clientID, sink: sink)
    }

    private func sendInput(_ data: Data, to id: UUID, clientID: String, sink: Sink) {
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
    }

    private func resize(_ id: UUID, columns: UInt16, rows: UInt16, clientID: String) {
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
    }

    private func registerPushToken(_ tokenData: Data, for clientID: String) {
        // Empty means forget me. Stored nil rather than "", which the push path would send to APNs.
        let hex = tokenData.isEmpty
            ? nil
            : tokenData.map { String(format: "%02x", $0) }.joined()
        PushTokenStore.shared.set(hex, for: clientID)
        terminalLog.notice("a phone \(hex == nil ? "asked to be forgotten" : "registered a push token", privacy: .public)")
    }
}
