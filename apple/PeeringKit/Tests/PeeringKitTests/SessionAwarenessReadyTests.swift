import RemoteCore
import Testing

@testable import PeeringKit

struct SessionAwarenessReadyTests {
    private func notification(
        from previous: ClientSession.Phase, to phase: ClientSession.Phase,
        deliberate: Bool = false, resuming: Bool = false, hostID: String? = nil
    ) -> SessionAwareness.Notification? {
        SessionAwareness.notification(from: previous, to: phase, hostName: "Studio", hostID: hostID, deliberate: deliberate, resuming: resuming)
    }

    @Test func aMacBecomingReadyIsAnnouncedByName() throws {
        let note = try #require(notification(from: .handshaking, to: .ready))
        #expect(note.kind == .connected)
        #expect(note.title.contains("Studio"))
    }

    @Test func aMacQuietlyPutBackIsNotAnnounced() {
        #expect(notification(from: .handshaking, to: .ready, resuming: true) == nil)
    }

    @Test func aFailureWhileRepairingIsNotAnnounced() {
        #expect(notification(from: .connecting, to: .failed("no route"), resuming: true) == nil)
    }

    @Test func aFailureCarriesTheMacsOwnWording() throws {
        let note = try #require(notification(from: .connecting, to: .failed("Turn on Remote Login")))
        #expect(note.kind == .connectionEnded)
        #expect(note.body == "Turn on Remote Login")
    }

    @Test func thePairingCodeIsNeverInTheBanner() throws {
        let note = try #require(notification(from: .handshaking, to: .confirming(code: "123456")))
        #expect(note.kind == .awaitingPairingCode)
        #expect(!note.title.contains("123456"))
        #expect(!note.body.contains("123456"))
    }

    @Test func aDropAfterTheSessionWasHeldIsAnnouncedButADeliberateOneIsNot() {
        #expect(notification(from: .ready, to: .disconnected)?.kind == .connectionEnded)
        #expect(notification(from: .ready, to: .disconnected, deliberate: true) == nil)
    }

    @Test func leavingASessionNeverHeldIsNotNews() {
        #expect(notification(from: .failed("x"), to: .disconnected) == nil)
        #expect(notification(from: .idle, to: .disconnected) == nil)
    }

    @Test func theConnectionStagesBeforeReadyAreSilent() {
        #expect(notification(from: .idle, to: .connecting) == nil)
        #expect(notification(from: .connecting, to: .handshaking) == nil)
        #expect(notification(from: .ready, to: .idle) == nil)
    }

    @Test func theSamePhaseTwiceIsNotAnEvent() {
        #expect(notification(from: .ready, to: .ready) == nil)
    }

    @Test func theHostIDKeepsTwoMacsBannersApart() throws {
        let one = try #require(notification(from: .handshaking, to: .ready, hostID: "mac-1"))
        let two = try #require(notification(from: .handshaking, to: .ready, hostID: "mac-2"))
        #expect(one.identifier != two.identifier)
    }
}
