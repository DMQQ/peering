import Foundation
import Testing
@testable import RemoteCore

struct ClientHelloSessionRefTests {
    @Test func aHelloFromBeforeTheFieldDecodesWithoutIt() throws {
        let old = #"{"clientID":"c","clientName":"n","protocolVersion":20,"wantsPairing":false}"#
        let hello = try JSONDecoder().decode(ClientHello.self, from: Data(old.utf8))
        #expect(hello.sessionRef == nil)
    }
}
