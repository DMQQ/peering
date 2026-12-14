import Dispatch
import Foundation
import Testing

@testable import RemoteCore

@Suite("Dropping what the pacer is still holding")
struct QuicPacerResetTests {
    @Test("a reset forgets packets that were waiting for their time and writes none of them")
    func resetDropsWaitingPackets() {
        let queue = DispatchQueue(label: "test.pacer")
        let written = Counter()
        let pacer = QuicPacer(queue: queue) { _ in written.add() }
        let destination = QuicAddress.fixture("203.0.113.1:4000")
        queue.sync {
            pacer.submit([QuicConnection.Packet(bytes: Data([1]), destination: destination, delay: .seconds(60))])
            #expect(!pacer.isEmpty)
            pacer.reset()
            #expect(pacer.isEmpty)
        }
        #expect(written.value == 0)
    }
}
