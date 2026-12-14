import Foundation
import Network
import Testing

@testable import RemoteCore

@Suite("What a session calls things")
struct ClientSessionVocabularyTests {
    @Test func onlyAPhaseWithALiveSessionHoldsOne() {
        let holding: [ClientSession.Phase] = [.connecting, .handshaking, .confirming(code: "123456"), .ready]
        let letGo: [ClientSession.Phase] = [.idle, .failed("no"), .disconnected]
        #expect(holding.allSatisfy { $0.holdsSession })
        #expect(letGo.allSatisfy { !$0.holdsSession })
    }

    @Test func theDatagramLaneSummaryNamesEveryCounter() {
        let counts = ClientSession.DatagramCounts(received: 9, fromPeer: 4, refused: 2, pictures: 3)
        #expect(counts.summary == "9 received, 4 from the Mac, 2 unreadable, 3 pictures")
    }

    @Test func everyTargetNamesItselfForTheScreenThatShowsIt() throws {
        let port = try #require(NWEndpoint.Port(rawValue: 4000))
        let host = DiscoveredHost(
            id: "mac-1", name: "Studio", endpoint: .hostPort(host: "127.0.0.1", port: port),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        )
        let entitlement = RelayEntitlement()
        #expect(ClientSession.Target.discovered(host).displayName == "Studio")
        #expect(ClientSession.Target.address(host: "10.0.0.2", port: 4000).displayName == "10.0.0.2:4000")
        #expect(ClientSession.Target.relay(hostID: "mac-1", name: "Relay Mac", entitlement: entitlement).displayName == "Relay Mac")
        #expect(ClientSession.Target.relayPairing(hostID: "mac-1", name: "New Mac", entitlement: entitlement).displayName == "New Mac")
        #expect(ClientSession.Target.tailnet(hostID: "mac-1", name: "Tail Mac", host: "100.64.0.1", port: 4000).displayName == "Tail Mac")
    }

    @Test func everySessionFailureHasASentenceAndAReason() {
        let failures: [(ClientSession.Failure, ClientSession.FailureReason, String)] = [
            (.busy, .busy, "already connecting"),
            (.anotherDeviceConnected, .anotherDevice, "Another device"),
            (.protocolMismatch(client: 3, host: 5), .protocolMismatch, "protocol v5 and this app speaks v3"),
            (.commitmentMismatch, .handshake, "did not match its commitment"),
            (.noServerKey, .handshake, "did not expose a public key"),
            (.pinMismatch(hostID: "m"), .pinMismatch, "not the Mac you paired with"),
            (.noPinOnFile(hostID: "m"), .noPinOnFile, "no pairing on file"),
            (.handshakeTimedOut, .timedOut, "did not finish setting up"),
            (.pinsUnreadable, .pinsUnreadable, "Keychain"),
            (.hostIDMismatch(dialled: "a", answered: "b"), .hostIDMismatch, "A different Mac answered: b, not a"),
            (.unexpected(.pong, expected: "serverHello"), .handshake, "Expected serverHello from the Mac"),
            (.identity("no key"), .identity, "no key"),
        ]
        for (failure, reason, fragment) in failures {
            #expect(failure.reason == reason)
            #expect(failure.errorDescription?.contains(fragment) == true, "\(failure) read \(failure.errorDescription ?? "nothing")")
        }
        #expect(ClientSession.Failure.identity("no key").cause == nil)
    }

    @Test func everyConnectionFailureHasASentenceAndOnlyTheOnesTheAppCanWordHaveACause() {
        #expect(ClientConnection.Failure.invalidPort(0).errorDescription == "0 is not a usable TCP port.")
        #expect(ClientConnection.Failure.cancelled.errorDescription == "Connection cancelled.")
        #expect(ClientConnection.Failure.refused("busy").errorDescription == "The Mac refused the session: busy")
        #expect(ClientConnection.Failure.transport("odd").errorDescription == "odd")
        #expect(ClientSession.FailureCause(ClientConnection.Failure.refused("busy")) == .hostRefused(message: "busy"))
        #expect(ClientSession.FailureCause(ClientConnection.Failure.cancelled) == nil)
        #expect(ClientSession.FailureCause(ClientConnection.Failure.invalidPort(0)) == nil)
        #expect(ClientSession.FailureCause(ClientConnection.Failure.malformed("x")) == .handshakeUnreadable)
    }

    @Test func aTransportErrorKeepsItsKindAndAFramingErrorKeepsItsSentence() {
        let refused = ClientConnection.Failure.transport(from: NWError.posix(.ECONNREFUSED))
        #expect(refused == .network(NetworkFailureText.kind(of: NWError.posix(.ECONNREFUSED))))
        let framing = ClientConnection.Failure.transport(from: FramingError.zeroLengthFrame)
        if case .malformed(let sentence) = framing {
            #expect(!sentence.isEmpty)
        } else {
            Issue.record("a framing error became \(framing)")
        }
        struct Odd: Error {}
        if case .transport = ClientConnection.Failure.transport(from: Odd()) {} else {
            Issue.record("an unknown error was not carried as a transport failure")
        }
    }
}
