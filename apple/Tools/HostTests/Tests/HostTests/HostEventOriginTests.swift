import Foundation
import Testing

@testable import HostSources

struct HostEventOriginTests {
    private func outlivesItsServer(_ event: HostEvent) -> Bool {
        // No default on purpose: a new case stops this file compiling until it has an arm here and a test below that decides it.
        switch event {
        case .listening, .stopped, .clientConnected, .clientDisconnected,
             .pairingCode, .pairingNeedsApproval, .pairingCompleted, .pairingAbandoned, .unpairRequested,
             .failed, .listenerFailed:
            break
        }
        return event.outlivesItsServer
    }

    @Test func aListenerThatStoppedIsStillHeardOnceItsServerIsGone() {
        #expect(outlivesItsServer(.stopped))
    }

    @Test func aListenerThatFailedIsStillHeardOnceItsServerIsGone() {
        #expect(outlivesItsServer(.listenerFailed("The port was taken.")))
    }

    @Test func aPairingThatCompletedIsStillHeardOnceItsServerIsGone() {
        #expect(outlivesItsServer(.pairingCompleted(sessionID: UUID(), clientName: "Phone", accepted: true)))
        #expect(outlivesItsServer(.pairingCompleted(sessionID: UUID(), clientName: "Phone", accepted: false)))
    }

    @Test func aPairingThatWasAbandonedIsStillHeardOnceItsServerIsGone() {
        #expect(outlivesItsServer(.pairingAbandoned(sessionID: UUID())))
    }

    @Test func aPhoneAskingToBeForgottenIsStillHeardOnceItsServerIsGone() {
        #expect(outlivesItsServer(.unpairRequested(clientID: "phone")))
    }

    @Test func aListenerComingUpIsNotHeardOnceItsServerIsGone() {
        #expect(!outlivesItsServer(.listening(port: 7000)))
    }

    @Test func aClientArrivingIsNotHeardOnceItsServerIsGone() {
        let event = HostEvent.clientConnected(clientID: "phone", clientName: "Phone", viaRelay: false, acceptsFileOffers: true, detail: "")
        #expect(!outlivesItsServer(event))
    }

    @Test func aClientLeavingIsNotHeardOnceItsServerIsGone() {
        #expect(!outlivesItsServer(.clientDisconnected(clientID: "phone", clientName: "Phone")))
    }

    @Test func aPairingCodeIsNotHeardOnceItsServerIsGone() {
        let event = HostEvent.pairingCode(sessionID: UUID(), code: "123456", secret: Data(), clientName: "Phone", isRemote: false)
        #expect(!outlivesItsServer(event))
    }

    @Test func aPairingWaitingForApprovalIsNotHeardOnceItsServerIsGone() {
        #expect(!outlivesItsServer(.pairingNeedsApproval(sessionID: UUID(), clientName: "Phone")))
    }

    @Test func aFailureOfOneConnectionIsNotHeardOnceItsServerIsGone() {
        #expect(!outlivesItsServer(.failed("A connection was refused.")))
        #expect(!outlivesItsServer(.failed(verbatim: "refused")))
    }
}
