import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    @Suite("The congestion controller a connection runs")
    struct QuicCongestionControlTests {
        @Test("the Mac measures what the path carries, which only the bandwidth-based controller does")
        func theSenderEstimatesThePathsBandwidth() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()

                let burst = Frame(kind: .terminalEvent, payload: Data(repeating: 7, count: 48 * 1024))
                for _ in 0 ..< 16 { network.mac?.send(burst) }
                try network.run(until: { network.arrived.phone.count >= 16 })
                try network.run(until: { (network.mac?.connection.pathSample?.bandwidthBytesPerSecond ?? 0) > 0 }, within: 2)

                #expect(network.arrived.phone.count == 16)
                #expect((network.mac?.connection.pathSample?.bandwidthBytesPerSecond ?? 0) > 0)
            }
        }
    }
}
