import Foundation
import Testing
@testable import RemoteCore

struct ClientHelloTakesOverTests {
    @Test func aHelloFromBeforeTheFieldDecodesAsNotTakingOver() throws {
        let old = #"{"clientID":"c","clientName":"n","protocolVersion":20,"wantsPairing":false}"#
        let hello = try JSONDecoder().decode(ClientHello.self, from: Data(old.utf8))
        #expect(hello.takesOver == nil)
    }

    @Test func theRefusalCodeIsStableBecauseAnOlderPeerMatchesIt() {
        #expect(ErrorPayload.anotherDeviceCode == "anotherDevice")
    }
}
