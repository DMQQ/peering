import Foundation
import Testing

@testable import SSHCore

@Suite("An SSH session with a real server", .serialized)
struct SSHLiveSessionTests {
    /// What a session has reported so far, for a test to wait on.
    private actor Reported {
        private(set) var output = ""
        private(set) var failure: SSHSessionError?
        private(set) var isConnected = false
        private(set) var isClosed = false

        func follow(_ session: SSHSession) async {
            for await event in session.events {
                switch event {
                case .connected: isConnected = true
                case .output(let data): output += String(decoding: data, as: UTF8.self)
                case .failed(let error): failure = error
                case .closed: isClosed = true
                case .hostKeyAccepted, .outputDropped: break
                }
            }
        }
    }

    private func withSession(offersShell: Bool = true, _ body: (SSHSession, Reported) async throws -> Void) async throws {
        let server = try await LocalSSHServer(offersShell: offersShell)
        let session = SSHSession(host: server.host, credential: .password("x"), knownHosts: SSHKnownHosts(backend: InMemorySecretBackend())) { _ in true }
        let reported = Reported()
        let following = Task { await reported.follow(session) }
        session.connect()
        do { try await body(session, reported) } catch {
            session.close()
            await server.stop()
            throw error
        }
        session.close()
        await server.stop()
        _ = await following.value
    }

    private func eventually(within seconds: Double = 5, _ condition: () async -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return await condition()
    }

    private func outcome(_ work: @escaping @Sendable () async throws -> Void) -> Task<SSHSessionError?, Never> {
        Task {
            do { try await work() } catch { return error as? SSHSessionError ?? .transport(String(describing: error)) }
            return nil
        }
    }

    private func isNotConnected(_ error: SSHSessionError?) -> Bool {
        if case .notConnected = error { return true }
        return false
    }

    /// An address behind a firewall that drops packets takes the server minutes to give up on.
    @Test("a forward the server never answers does not hold up typing, and ends with the session")
    func aSilentForwardLeavesTheShellUsable() async throws {
        try await withSession { session, reported in
            session.send(Data("one".utf8))
            try #require(await eventually { await reported.output == "one" }, "the shell never echoed")
            let forward = outcome { _ = try await session.openDirectChannel(to: "10.0.0.1", port: LocalSSHServer.silentPort, from: 5000) }

            session.send(Data("two".utf8))
            #expect(await eventually { await reported.output == "onetwo" }, "typing waited for the forward")

            session.close()
            #expect(isNotConnected(await forward.value))
        }
    }

    @Test("a forward the server refuses says so and leaves the shell usable")
    func aRefusedForwardLeavesTheShellUsable() async throws {
        try await withSession { session, reported in
            session.send(Data("one".utf8))
            try #require(await eventually { await reported.output == "one" })
            let refusal = await outcome { _ = try await session.openDirectChannel(to: "10.0.0.1", port: 2, from: 5000) }.value
            guard case .forward = refusal else {
                Issue.record("expected a refused forward, got \(String(describing: refusal))")
                return
            }
            session.send(Data("two".utf8))
            #expect(await eventually { await reported.output == "onetwo" })
        }
    }

    @Test("a request made as the session closes is answered and not left waiting")
    func requestsBehindACloseAreRefused() async throws {
        try await withSession { session, reported in
            session.send(Data("one".utf8))
            try #require(await eventually { await reported.output == "one" })
            session.close()
            let listing = outcome { _ = try await session.listDirectory(at: ".") }
            let forward = outcome { _ = try await session.openDirectChannel(to: "10.0.0.1", port: 2, from: 5000) }

            #expect(await eventually { await reported.isClosed })
            #expect(isNotConnected(await listing.value))
            #expect(isNotConnected(await forward.value))
        }
    }

    @Test("a server that signs the person in and refuses a shell says so before it closes")
    func aRefusedShellIsReported() async throws {
        try await withSession(offersShell: false) { _, reported in
            #expect(await eventually(within: 10) { await reported.isClosed })
            #expect(await reported.isConnected)
            guard case .transport = await reported.failure else {
                Issue.record("the session closed without a reason: \(String(describing: await reported.failure))")
                return
            }
        }
    }
}
