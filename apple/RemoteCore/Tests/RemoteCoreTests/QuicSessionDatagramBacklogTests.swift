import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A picture's sender waiting for the datagram queue to shorten")
    struct QuicSessionDatagramBacklogTests {
        private func withNetwork(_ body: (SimulatedNetwork, QuicSession) throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                try body(network, try #require(network.mac))
            }
        }

        private static func picture(_ fill: UInt8) -> Frame {
            Frame(kind: .videoFrame, payload: Data(repeating: fill, count: 40_000))
        }

        /// More waiting than the longest wait the session allows (2 MB).
        private static func fillTheDatagramQueue(of session: QuicSession) {
            var queued = 0
            while session.connection.datagramBacklogBytes <= 2_000_000, queued < 200 {
                session.send(picture(UInt8(truncatingIfNeeded: queued)))
                queued += 1
            }
        }

        @Test("a picture sent on a clear path is done at once")
        func aClearPathDoesNotHoldThePicture() async throws {
            try await withNetwork { _, mac in
                let done = Counter()
                mac.send(Frame(kind: .videoFrame, payload: Data(repeating: 1, count: 8_000)), completion: { _ in done.add() })
                #expect(done.value == 1)
            }
        }

        @Test("a picture sent behind a long datagram queue is held until the queue has gone out")
        func aLongQueueHoldsThePictureUntilItShortens() async throws {
            try await withNetwork { network, mac in
                Self.fillTheDatagramQueue(of: mac)
                #expect(mac.connection.datagramBacklogBytes > 2_000_000)
                let done = Counter()
                mac.send(Self.picture(2), completion: { _ in done.add() })
                mac.releaseDatagramWaiters()
                #expect(done.value == 0, "the queue is still long")

                try network.run(until: { mac.connection.datagramBacklogBytes < 32_768 }, within: 20)
                mac.releaseDatagramWaiters()
                #expect(done.value == 1)
                mac.releaseDatagramWaiters()
                #expect(done.value == 1, "released once")
            }
        }

        @Test("a connection that ends while a picture waits tells the sender it will not be sent")
        func anEndingConnectionFailsTheWaitingPicture() async throws {
            try await withNetwork { _, mac in
                Self.fillTheDatagramQueue(of: mac)
                let failures = Counter()
                mac.send(Self.picture(3), completion: { error in if error != nil { failures.add() } })
                mac.failWaiting(QuicFrameLink.Closed())
                #expect(failures.value == 1)
            }
        }

        @Test("a picture many datagrams long arrives whole at the denser parity")
        func denserParityCarriesAWholePicture() async throws {
            try await withNetwork { network, mac in
                mac.parityGroup = 4
                let picture = Self.picture(4)
                mac.send(picture)
                try network.run(until: { !network.arrived.phone.isEmpty })
                #expect(network.arrived.phone == [picture])
            }
        }

        /// A repair packet one byte too large for a datagram is refused without a word, and one lost packet then costs the whole picture.
        @Test("a picture sent at a denser parity survives two losses the usual parity could not repair")
        func denserParityRepairsTwoLosses() async throws {
            try await withNetwork { network, mac in
                mac.parityGroup = 4
                let picture = Self.picture(4)
                mac.send(picture)
                // Two of the first ten pieces, in different fours: one group at the usual parity, which repairs a single loss.
                let packets = mac.connection.outgoing()
                try #require(packets.count > 6)
                for (index, packet) in packets.enumerated() where index != 1 && index != 6 {
                    network.phone.connection.receive(packet.bytes, from: network.relayAddress, to: packet.destination)
                }
                try network.run(until: { !network.arrived.phone.isEmpty })
                #expect(network.arrived.phone == [picture])
            }
        }
    }
}
