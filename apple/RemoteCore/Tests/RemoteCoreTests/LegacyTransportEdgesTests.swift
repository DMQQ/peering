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
        private func withService(_ body: (String) throws -> Void) rethrows {
            let service = "pl.dmq.peering.tests.pinstorage.\(UUID().uuidString)"
            defer {
                for account in ["pins", "pins-backup"] {
                    SecItemDelete(SecretStore.attributes([
                        kSecClass as String: kSecClassGenericPassword,
                        kSecAttrService as String: service,
                        kSecAttrAccount as String: account,
                    ]))
                }
            }
            try body(service)
        }

        @Test func aSlotNothingWasWrittenToReadsAsNotFoundRatherThanUnavailable() {
            withService { service in
                let storage = KeychainPinStorage(service: service, account: "pins")
                #expect(storage.read(.primary) == .notFound)
                #expect(storage.read(.backup) == .notFound)
            }
        }

        @Test func whatIsWrittenReadsBack() {
            withService { service in
                let storage = KeychainPinStorage(service: service, account: "pins")
                #expect(storage.write(Data("one".utf8), to: .primary))
                #expect(storage.read(.primary) == .found(Data("one".utf8)))
            }
        }

        @Test func writingAgainReplacesTheStoredBytes() {
            withService { service in
                let storage = KeychainPinStorage(service: service, account: "pins")
                #expect(storage.write(Data("one".utf8), to: .primary))
                #expect(storage.write(Data("two".utf8), to: .primary))
                #expect(storage.read(.primary) == .found(Data("two".utf8)))
            }
        }

        @Test func thePrimaryAndTheBackupAreSeparateItems() {
            withService { service in
                let storage = KeychainPinStorage(service: service, account: "pins")
                #expect(storage.write(Data("primary".utf8), to: .primary))
                #expect(storage.read(.backup) == .notFound)
                #expect(storage.write(Data("backup".utf8), to: .backup))
                #expect(storage.read(.primary) == .found(Data("primary".utf8)))
                #expect(storage.read(.backup) == .found(Data("backup".utf8)))
            }
        }

        @Test func aPinRecordedByOneStoreIsKnownToTheNextOneOpenedOnTheSameItem() {
            withService { service in
                let first = PinStore(service: service, account: "pins")
                #expect(first.record(peerID: "phone", publicKey: Data([1, 2, 3])))

                let second = PinStore(service: service, account: "pins")
                #expect(second.isAvailable)
                #expect(second.pin(for: "phone") == Data([1, 2, 3]))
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
