import Citadel
import Crypto
import Foundation
import NIO
import NIOSSH

@testable import SSHCore

/// A real SSH server on this machine, for what only a connection can show.
/// Unchecked because `SSHServer` does not say it is `Sendable`: it is configured in `init` and only closed after.
final class LocalSSHServer: @unchecked Sendable {
    /// A forward to this port is never answered; to any other it is refused.
    static let silentPort = 1

    private let server: SSHServer
    private let forwards: Forwards
    let port: Int

    init(offersShell: Bool) async throws {
        let listener = try await Self.freePort()
        port = listener
        forwards = Forwards()
        server = try await SSHServer.host(
            host: "127.0.0.1", port: listener, hostKeys: [NIOSSHPrivateKey(ed25519Key: .init())], authenticationDelegate: AcceptAnyone()
        )
        if offersShell { server.enableShell(withDelegate: Echo()) }
        server.enableDirectTCPIP(withDelegate: forwards)
    }

    func stop() async {
        forwards.release()
        try? await server.close()
    }

    var host: SSHHost { SSHHost(name: "Local", hostname: "127.0.0.1", port: port, username: "someone") }

    private static func freePort() async throws -> Int {
        let channel = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton).bind(host: "127.0.0.1", port: 0).get()
        let port = channel.localAddress?.port
        try await channel.close()
        guard let port else { throw SSHSessionError.notConnected }
        return port
    }

    private struct AcceptAnyone: NIOSSHServerUserAuthenticationDelegate {
        var supportedAuthenticationMethods: NIOSSHAvailableUserAuthenticationMethods { .password }

        func requestReceived(request: NIOSSHUserAuthenticationRequest, responsePromise: EventLoopPromise<NIOSSHUserAuthenticationOutcome>) {
            responsePromise.succeed(.success)
        }
    }

    private struct Echo: ShellDelegate {
        func startShell(inbound: AsyncStream<ShellClientEvent>, outbound: ShellOutboundWriter, context: SSHShellContext) async throws {
            for await case .stdin(let bytes) in inbound { outbound.write(bytes) }
        }
    }

    private final class Forwards: DirectTCPIPDelegate, @unchecked Sendable {
        struct Refused: Error {}

        /// Guards `waiting`.
        private let lock = NSLock()
        private var waiting: [EventLoopPromise<Void>] = []

        func initializeDirectTCPIPChannel(_ channel: Channel, request: SSHChannelType.DirectTCPIP, context: SSHContext) -> EventLoopFuture<Void> {
            guard request.targetPort == LocalSSHServer.silentPort else { return channel.eventLoop.makeFailedFuture(Refused()) }
            let promise = channel.eventLoop.makePromise(of: Void.self)
            lock.withLock { waiting.append(promise) }
            return promise.futureResult
        }

        func release() {
            let promises = lock.withLock { () -> [EventLoopPromise<Void>] in
                defer { waiting = [] }
                return waiting
            }
            for promise in promises { promise.fail(Refused()) }
        }
    }
}
