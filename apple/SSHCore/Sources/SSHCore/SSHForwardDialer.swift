import Citadel
import Foundation
import NIO
import NIOSSH

/// Opens the channels of port forwards beside the command loop: a server takes minutes to give up on an address that never answers, and keystrokes go through that loop.
/// Unchecked for the client, whose channel creation hops onto its own event loop; `waiting` and `hasEnded` are guarded by `lock`.
final class SSHForwardDialer: @unchecked Sendable {
    typealias ForwardChannel = NIOAsyncChannel<ByteBuffer, ByteBuffer>

    private let client: SSHClient
    private let lock = NSLock()
    private var waiting: [UUID: SSHReply<ForwardChannel>] = [:]
    private var hasEnded = false

    init(client: SSHClient) {
        self.client = client
    }

    func answer(_ request: SSHForwardRequest) {
        let id = UUID()
        let isAccepted = lock.withLock { () -> Bool in
            guard !hasEnded else { return false }
            waiting[id] = request.reply
            return true
        }
        guard isAccepted else { return SSHCommand.forward(request).refuse() }
        Task {
            do {
                let channel = try await open(to: request.host, port: request.port, from: request.localPort)
                if !request.reply.resume(returning: channel) { channel.channel.close(promise: nil) }
            } catch {
                request.reply.resume(throwing: SSHSessionError.forward(error))
            }
            _ = lock.withLock { waiting.removeValue(forKey: id) }
        }
    }

    /// The session is over: nothing still being opened will be used.
    func end() {
        let left = lock.withLock { () -> [SSHReply<ForwardChannel>] in
            hasEnded = true
            defer { waiting = [:] }
            return Array(waiting.values)
        }
        for reply in left { reply.resume(throwing: SSHSessionError.notConnected) }
    }

    /// The originator address is this phone's loopback port for the forward; `sshd` logs it, and a made-up value would lie about which tunnel a connection came through.
    private func open(to host: String, port: Int, from localPort: Int) async throws -> ForwardChannel {
        let originator = try SocketAddress(ipAddress: "127.0.0.1", port: localPort)
        let settings = SSHChannelType.DirectTCPIP(targetHost: host, targetPort: port, originatorAddress: originator)
        // Nothing to add: `createDirectTCPIPChannel` already installed the codec that turns `SSHChannelData` into `ByteBuffer`.
        let channel = try await client.createDirectTCPIPChannel(using: settings) { $0.eventLoop.makeSucceededVoidFuture() }
        // On the channel's own loop before anything can read from it: the async wrapping initialiser is one hop later, and a fast server's first bytes would be dropped.
        return try await channel.eventLoop.submit {
            try ForwardChannel(wrappingChannelSynchronously: channel)
        }.get()
    }
}
