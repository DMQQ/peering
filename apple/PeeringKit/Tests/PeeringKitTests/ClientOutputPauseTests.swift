import Testing

@testable import PeeringKit

struct ClientOutputPauseTests {
    private func connection(_ clientID: String, authorized: Bool = true, backedUp: Bool = false) -> ClientConnectionState {
        ClientConnectionState(clientID: clientID, isAuthorized: authorized, isBackedUp: backedUp)
    }

    private func outcome(wasAuthorized: Bool = true, surviving: [ClientConnectionState]) -> ClientOutputPause.AfterConnectionEnded {
        ClientOutputPause.afterConnectionEnded(clientID: "phone", wasAuthorized: wasAuthorized, surviving: surviving)
    }

    @Test func aClientWithABackedUpConnectionHasOne() {
        let connections = [connection("phone"), connection("phone", backedUp: true)]
        #expect(ClientOutputPause.hasBackedUpConnection(clientID: "phone", among: connections))
    }

    @Test func aClientWhoseConnectionsAreAllDrainingHasNone() {
        #expect(!ClientOutputPause.hasBackedUpConnection(clientID: "phone", among: [connection("phone"), connection("phone")]))
        #expect(!ClientOutputPause.hasBackedUpConnection(clientID: "phone", among: []))
    }

    @Test func anotherClientsBackedUpConnectionIsNotThisClients() {
        #expect(!ClientOutputPause.hasBackedUpConnection(clientID: "phone", among: [connection("tablet", backedUp: true)]))
    }

    @Test func aConnectionNotLetInYetDoesNotCountAsBackedUp() {
        #expect(!ClientOutputPause.hasBackedUpConnection(clientID: "phone", among: [connection("phone", authorized: false, backedUp: true)]))
    }

    @Test func theClientIsGoneWhenItsLastConnectionEnds() {
        #expect(outcome(surviving: []) == .clientGone)
        #expect(outcome(wasAuthorized: false, surviving: []) == .clientGone)
    }

    @Test func otherClientsConnectionsDoNotKeepAClientHere() {
        #expect(outcome(surviving: [connection("tablet"), connection("tablet", backedUp: true)]) == .clientGone)
    }

    @Test func aConnectionNotLetInYetDoesNotKeepAClientHere() {
        #expect(outcome(surviving: [connection("phone", authorized: false)]) == .clientGone)
    }

    @Test func thePauseIsLiftedWhenTheSurvivingConnectionIsDraining() {
        #expect(outcome(surviving: [connection("phone")]) == .lift)
    }

    @Test func thePauseIsKeptWhileASurvivingConnectionOfTheClientIsBackedUp() {
        #expect(outcome(surviving: [connection("phone", backedUp: true)]) == .keep)
        #expect(outcome(surviving: [connection("phone"), connection("phone", backedUp: true)]) == .keep)
    }

    @Test func anotherClientsBackedUpConnectionDoesNotKeepThisClientsPause() {
        #expect(outcome(surviving: [connection("phone"), connection("tablet", backedUp: true)]) == .lift)
    }

    @Test func aBackedUpConnectionNotLetInYetDoesNotKeepThePause() {
        #expect(outcome(surviving: [connection("phone"), connection("phone", authorized: false, backedUp: true)]) == .lift)
    }

    @Test func aConnectionThatWasNeverLetInLiftsNothingWhenItEnds() {
        #expect(outcome(wasAuthorized: false, surviving: [connection("phone")]) == .keep)
    }
}
