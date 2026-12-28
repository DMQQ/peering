import Foundation
import Network
import Security
import Testing

@testable import RemoteCore

private struct CannotBeEncoded: Encodable {
    struct Refusal: Error {}
    func encode(to encoder: any Encoder) throws { throw Refusal() }
}

private final class Outcome<Value: Sendable>: @unchecked Sendable {
    /// Guards `value`.
    private let lock = NSLock()
    private var value: Value?

    func set(_ new: Value) { lock.withLock { value = new } }
    var current: Value? { lock.withLock { value } }
}

@Suite("A client connection that is not open")
struct ClientConnectionNotOpenTests {
    @Test func aFrameSentWithACompletionReportsCancelledWhenNothingIsOpen() {
        let connection = ClientConnection(label: "test.not-open")
        let outcome = Outcome<ClientConnection.Failure?>()

        connection.send(Frame(kind: .ping, payload: Data()), completion: { error in
            outcome.set(error as? ClientConnection.Failure)
        })

        #expect(outcome.current == .some(.cancelled))
    }

    @Test func aPayloadThatCannotBeEncodedReportsTheEncodingErrorAndSendsNothing() {
        let connection = ClientConnection(label: "test.not-open")
        let outcome = Outcome<Bool>()

        connection.send(.command, CannotBeEncoded(), completion: { error in
            outcome.set(error is CannotBeEncoded.Refusal)
        })

        #expect(outcome.current == true)
    }
}

extension ClientPairingTests {
    @Suite("Pins kept on the Keychain")
    struct KeychainPins {
        /// Both shipped layouts, each under a service of its own that is emptied afterwards.
        private func withEachLayout(_ body: (KeychainPinBacking) throws -> Void) rethrows {
            let service = "pl.dmq.peering.tests.pinstorage.\(UUID().uuidString)"
            for items in [KeychainPinBacking.pairedPhones(service: service, account: "phones"), .pairedMacs(service: service, account: "macs")] {
                defer {
                    _ = items.delete(.primary)
                    _ = items.delete(.backup)
                }
                try body(items)
            }
        }

        @Test func aSlotNothingWasWrittenToReadsAsAbsentRatherThanUnreadable() {
            withEachLayout { items in
                #expect(items.read(.primary) == .absent)
                #expect(items.read(.backup) == .absent)
            }
        }

        @Test func whatIsWrittenReadsBack() {
            withEachLayout { items in
                #expect(items.write(Data("one".utf8), to: .primary))
                #expect(items.read(.primary) == .value(Data("one".utf8)))
            }
        }

        @Test func writingAgainReplacesTheStoredBytes() {
            withEachLayout { items in
                #expect(items.write(Data("one".utf8), to: .primary))
                #expect(items.write(Data("two".utf8), to: .primary))
                #expect(items.read(.primary) == .value(Data("two".utf8)))
            }
        }

        @Test func thePrimaryAndTheBackupAreSeparateItems() {
            withEachLayout { items in
                #expect(items.write(Data("primary".utf8), to: .primary))
                #expect(items.read(.backup) == .absent)
                #expect(items.write(Data("backup".utf8), to: .backup))
                #expect(items.read(.primary) == .value(Data("primary".utf8)))
                #expect(items.read(.backup) == .value(Data("backup".utf8)))
            }
        }

        @Test func aDeletedSlotIsAbsentAndDeletingItAgainStillSucceeds() {
            withEachLayout { items in
                #expect(items.write(Data("one".utf8), to: .primary))
                #expect(items.delete(.primary))
                #expect(items.read(.primary) == .absent)
                #expect(items.delete(.primary))
            }
        }

        @Test func aPinRecordedByOneStoreIsKnownToTheNextOneOpenedOnTheSameItems() {
            withEachLayout { items in
                let first = PinStore(backing: items)
                #expect(first.record(peerID: "peer", publicKey: Data([1, 2, 3])))

                let second = PinStore(backing: items)
                #expect(!second.isUnreadable)
                #expect(second.pin(for: "peer") == Data([1, 2, 3]))
                #expect(items.read(.backup) == items.read(.primary))
            }
        }
    }

    @Suite("The Mac's TLS listener and a client that pins its key")
    struct TLSHandshake {
        private struct Result: Sendable {
            let clientReached: Bool
            let observed: Data?
        }

        /// Dials a listener on loopback with the Mac's options and reports whether the client's handshake finished and which key it saw.
        private func handshake(
            mac: SelfSignedIdentity, client: SelfSignedIdentity, pinning pin: Data?
        ) async throws -> Result {
            let queue = DispatchQueue(label: "test.tls.handshake")
            let listener = try NWListener(using: NWParameters(
                tls: try TLSConfig.serverOptions(identity: mac, queue: queue),
                tcp: NWProtocolTCP.Options()
            ))
            listener.newConnectionHandler = { $0.start(queue: queue) }
            let port: NWEndpoint.Port = try await withCheckedThrowingContinuation { continuation in
                let once = Outcome<Bool>()
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .ready where once.current == nil:
                        once.set(true)
                        if let port = listener.port { continuation.resume(returning: port) }
                    case .failed(let error) where once.current == nil:
                        once.set(true)
                        continuation.resume(throwing: error)
                    default: break
                    }
                }
                listener.start(queue: queue)
            }
            defer { listener.cancel() }

            let observed = TLSConfig.ObservedKey()
            let connection = NWConnection(
                host: "127.0.0.1", port: port,
                using: NWParameters(
                    tls: TLSConfig.clientOptions(identity: client, pinnedServerKey: pin, observed: observed, queue: queue),
                    tcp: NWProtocolTCP.Options()
                )
            )
            defer { connection.cancel() }
            let reached: Bool = await withCheckedContinuation { continuation in
                let once = Outcome<Bool>()
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready where once.current == nil:
                        once.set(true)
                        continuation.resume(returning: true)
                    case .failed where once.current == nil, .waiting where once.current == nil:
                        once.set(true)
                        continuation.resume(returning: false)
                    default: break
                    }
                }
                connection.start(queue: queue)
            }
            return Result(clientReached: reached, observed: observed.value)
        }

        @Test func aMacWhoseKeyMatchesThePinIsReachedAndItsKeyIsRecorded() async throws {
            try await withTestEnds { client, mac in
                let result = try await handshake(mac: mac, client: client, pinning: mac.publicKeyBytes)
                #expect(result.clientReached)
                #expect(result.observed == mac.publicKeyBytes)
            }
        }

        @Test func aMacWhoseKeyIsNotThePinnedOneIsRefusedYetItsKeyIsStillRecorded() async throws {
            try await withTestEnds { client, mac in
                let result = try await handshake(mac: mac, client: client, pinning: Data(repeating: 7, count: 65))
                #expect(!result.clientReached)
                #expect(result.observed == mac.publicKeyBytes, "a refused key must still be observable, or the failure cannot say why")
            }
        }

        @Test func aFirstPairingWithNoPinAcceptsTheMacAndRecordsItsKey() async throws {
            try await withTestEnds { client, mac in
                let result = try await handshake(mac: mac, client: client, pinning: nil)
                #expect(result.clientReached)
                #expect(result.observed == mac.publicKeyBytes)
            }
        }
    }
}
