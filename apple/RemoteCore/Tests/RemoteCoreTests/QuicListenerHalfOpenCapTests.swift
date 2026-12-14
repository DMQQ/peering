import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("How many unfinished handshakes a listener holds for strangers")
    struct QuicListenerHalfOpenCapTests {
        private static let discard = QuicEndpoint.RelayRoute(address: .fixture("127.0.0.1:9"), token: Data(repeating: 1, count: 16))

        /// A new relay port, which counts handshakes under a source of its own.
        private static func attachPort(to listener: QuicListener) async throws -> QuicAddress {
            let before = listener.portDescriptors
            try listener.attachRelay(discard)
            #expect(await loopbackEventually { listener.portDescriptors.count == before.count + 1 })
            let descriptor = try #require(listener.portDescriptors.subtracting(before).first)
            return try #require(loopbackAddress(ofSocket: descriptor))
        }

        private static func sendInitials(_ count: Int, through sender: LoopbackInitialSender, to port: QuicAddress) throws {
            for _ in 0..<count { try sender.sendInitial(to: port) }
            #expect(sender.waitUntilRead(by: port))
        }

        /// One that owns no port: removing the owner closes the port the next Initial is sent through.
        private static func removeOneHandshake(from listener: QuicListener) {
            listener.queue.sync {
                let owners = Set(listener.ports.values.compactMap(\.owner))
                if let key = listener.entries.keys.first(where: { !owners.contains($0) }) { listener.remove(key) }
            }
        }

        @Test("a source holding eight handshakes open is refused a ninth, and room returns when one is removed")
        func theSourceCapRefusesTheNextInitial() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let port = try await Self.attachPort(to: listener)
                let sender = try LoopbackInitialSender(configuration: QuicConfiguration(identity: client))
                defer { sender.close() }

                try Self.sendInitials(QuicListener.halfOpenPerSourceLimit + 1, through: sender, to: port)
                #expect(listener.halfOpenCount == QuicListener.halfOpenPerSourceLimit)

                Self.removeOneHandshake(from: listener)
                #expect(listener.halfOpenCount == QuicListener.halfOpenPerSourceLimit - 1)
                try Self.sendInitials(1, through: sender, to: port)
                #expect(listener.halfOpenCount == QuicListener.halfOpenPerSourceLimit)
            }
        }

        @Test("another source is not refused for the first one's handshakes, until the whole listener is full")
        func theTotalCapRefusesTheNextInitial() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let sender = try LoopbackInitialSender(configuration: QuicConfiguration(identity: client))
                defer { sender.close() }

                let fullSources = QuicListener.halfOpenLimit / QuicListener.halfOpenPerSourceLimit
                for _ in 0..<fullSources {
                    try Self.sendInitials(QuicListener.halfOpenPerSourceLimit, through: sender, to: try await Self.attachPort(to: listener))
                }
                #expect(listener.halfOpenCount == QuicListener.halfOpenLimit)

                let latecomer = try await Self.attachPort(to: listener)
                try Self.sendInitials(1, through: sender, to: latecomer)
                #expect(listener.halfOpenCount == QuicListener.halfOpenLimit, "the source has none open, and the listener is full")

                Self.removeOneHandshake(from: listener)
                try Self.sendInitials(1, through: sender, to: latecomer)
                #expect(listener.halfOpenCount == QuicListener.halfOpenLimit)
            }
        }
    }
}

extension ClientPairingTests.QuicListenerHalfOpenCapTests {
    @Test("an Initial that quiche refuses opens nothing, and leaves no handshake behind")
    func aDamagedInitialIsRemoved() async throws {
        try await withTestEnds { client, mac in
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
            defer { listener.cancel() }
            let links = Counter()
            listener.onLink = { _, _ in links.add() }
            let sender = try LoopbackInitialSender(configuration: QuicConfiguration(identity: client))
            defer { sender.close() }
            let lan = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))

            try sender.sendTruncatedInitial(to: lan)
            #expect(sender.waitUntilRead(by: lan))
            #expect(listener.queue.sync { listener.entries.count } == 0)
            #expect(listener.halfOpenCount == 0)
        }
    }

    @Test("a relay port attached after the listener stopped is closed at once and never kept")
    func aPortAttachedAfterCancelIsClosed() async throws {
        try await withTestEnds { _, mac in
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
            listener.cancel()
            try listener.attachRelay(.init(address: .fixture("127.0.0.1:9"), token: Data(repeating: 1, count: 16)))
            #expect(listener.queue.sync { listener.ports.isEmpty })
        }
    }
}
