import Foundation
import Network

@testable import RemoteCore

/// A relay's signalling socket on loopback. Every client message is recorded and answered from a script, so the phone's real WebSocket code runs against it.
final class RelaySignallingServer: @unchecked Sendable {
    struct Received: Sendable {
        let text: String
        let object: [String: RelayJSON]

        var type: String {
            if case .string(let value) = object["type"] { return value }
            return ""
        }

        func string(_ key: String) -> String? {
            if case .string(let value) = object[key] { return value }
            return nil
        }
    }

    enum Reply: Sendable {
        case text(String)
        case garbage
        case close
    }

    typealias Script = @Sendable (Received) -> [Reply]

    private let listener: NWListener
    private let queue = DispatchQueue(label: "test.relay-signalling-server")
    private let script: Script
    /// Guards every property below.
    private let lock = NSLock()
    private var log: [Received] = []
    private var open: [ObjectIdentifier: NWConnection] = [:]
    private var accepted = 0
    private var closed = 0

    private(set) var url = URL(fileURLWithPath: "/")

    init(script: @escaping Script = { _ in [] }) async throws {
        self.script = script
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            let once = LockedOnce()
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    if once.first(), let port = listener.port?.rawValue { continuation.resume(returning: port) }
                case .failed(let error):
                    if once.first() { continuation.resume(throwing: error) }
                default: break
                }
            }
            listener.start(queue: queue)
        }
        url = URL(string: "ws://127.0.0.1:\(port)") ?? url
    }

    func stop() {
        listener.cancel()
        let connections = lock.withLock { Array(open.values) }
        connections.forEach { $0.cancel() }
    }

    var received: [Received] { lock.withLock { log } }
    var connectionsAccepted: Int { lock.withLock { accepted } }
    var connectionsClosed: Int { lock.withLock { closed } }

    static func json(_ fields: [String: Any]) -> Reply {
        let data = (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])) ?? Data()
        return .text(String(decoding: data, as: UTF8.self))
    }

    private func accept(_ connection: NWConnection) {
        let key = ObjectIdentifier(connection)
        lock.withLock {
            accepted += 1
            open[key] = connection
        }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.forget(key)
            default: break
            }
        }
        connection.start(queue: queue)
        read(connection, key: key)
    }

    private func forget(_ key: ObjectIdentifier) {
        lock.withLock {
            if open.removeValue(forKey: key) != nil { closed += 1 }
        }
    }

    private func read(_ connection: NWConnection, key: ObjectIdentifier) {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self else { return }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                as? NWProtocolWebSocket.Metadata
            if error != nil || metadata?.opcode == .close {
                connection.cancel()
                return
            }
            if metadata?.opcode == .text, let data {
                respond(to: data, on: connection)
            }
            read(connection, key: key)
        }
    }

    private func respond(to data: Data, on connection: NWConnection) {
        guard let object = try? JSONDecoder().decode([String: RelayJSON].self, from: data) else { return }
        let message = Received(text: String(decoding: data, as: UTF8.self), object: object)
        lock.withLock { log.append(message) }
        for reply in script(message) {
            switch reply {
            case .text(let text): send(Data(text.utf8), opcode: .text, on: connection)
            case .garbage: send(Data("{ not json".utf8), opcode: .text, on: connection)
            case .close: send(Data(), opcode: .close, on: connection)
            }
        }
    }

    private func send(_ data: Data, opcode: NWProtocolWebSocket.Opcode, on connection: NWConnection) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: opcode)
        let context = NWConnection.ContentContext(identifier: "reply", metadata: [metadata])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .idempotent)
    }
}

private final class LockedOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func first() -> Bool {
        lock.withLock {
            defer { fired = true }
            return !fired
        }
    }
}

extension RelaySignallingServer {
    static let controlTokenHex = "00112233445566778899aabbccddeeff"
    static let videoTokenHex = "ffeeddccbbaa99887766554433221100"

    static func sessionReady(remainingSeconds: UInt64? = nil) -> Reply {
        var fields: [String: Any] = [
            "type": "sessionReady",
            "controlHost": "203.0.113.5", "controlPort": 4001,
            "videoHost": "203.0.113.6", "videoPort": 4002,
            "controlToken": controlTokenHex, "videoToken": videoTokenHex,
        ]
        if let remainingSeconds { fields["remainingSeconds"] = remainingSeconds }
        return json(fields)
    }

    static func error(_ code: String, _ message: String = "no") -> Reply {
        json(["type": "error", "code": code, "message": message])
    }

    static func presence(_ hostID: String, online: Bool) -> Reply {
        json(["type": "hostPresence", "hostId": hostID, "online": online])
    }
}
