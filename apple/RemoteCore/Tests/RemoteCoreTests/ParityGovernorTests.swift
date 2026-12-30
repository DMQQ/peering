import Foundation
import Testing

@testable import RemoteCore

@Suite("How much parity a QUIC link is given")
struct ParityGovernorTests {
    private static let path = QuicAddress(host: "192.0.2.1", port: 4000)
    private static let otherPath = QuicAddress(host: "192.0.2.2", port: 4000)

    private func sample(sent: UInt64, lost: UInt64, on peer: QuicAddress? = path) throws -> QuicConnection.PathSample {
        QuicConnection.PathSample(
            roundTrip: .zero, minimumRoundTrip: .zero, congestionWindowBytes: 0, deliveryRateBytesPerSecond: 0, bandwidthBytesPerSecond: 0,
            lostBytes: lost, sentBytes: sent, peer: try #require(peer)
        )
    }

    /// What each of `count` readings answers on a link that sends 200 kB and loses `lossPercent` of it between two readings.
    private func answers(
        _ governor: inout ParityGovernor<Int>, readings count: Int, lossPercent: UInt64, from start: (sent: UInt64, lost: UInt64) = (0, 0)
    ) throws -> [Int?] {
        try (0..<UInt64(count)).map { index in
            governor.group(for: try sample(sent: start.sent + index * 200_000, lost: start.lost + index * 2_000 * lossPercent), on: 1)
        }
    }

    @Test("a link that starts losing packets is protected on the next reading, and told once", arguments: [(3, 6), (8, 4)])
    func lossRaisesParityAtOnce(lossPercent: UInt64, group: Int) throws {
        var governor = ParityGovernor<Int>()
        #expect(try answers(&governor, readings: 4, lossPercent: lossPercent) == [nil, group, nil, nil])
    }

    @Test("a clean link gives up protection only after five clean seconds")
    func cleanLinkLowersParityLate() throws {
        var governor = ParityGovernor<Int>()
        #expect(try answers(&governor, readings: 12, lossPercent: 0) == Array(repeating: nil, count: 10) + [20, nil])
    }

    @Test("loss from long ago is forgotten")
    func oldLossIsForgotten() throws {
        var governor = ParityGovernor<Int>()
        _ = try answers(&governor, readings: 5, lossPercent: 8)
        let later = try answers(&governor, readings: 14, lossPercent: 0, from: (1_000_000, 64_000))
        #expect(later.compactMap { $0 }.last == 20)
    }

    @Test("a few packets say nothing about a link")
    func tooLittleSent() throws {
        var governor = ParityGovernor<Int>()
        _ = governor.group(for: try sample(sent: 0, lost: 0), on: 1)
        #expect(governor.group(for: try sample(sent: 119_999, lost: 60_000), on: 1) == nil)
        #expect(governor.group(for: try sample(sent: 120_000, lost: 60_000), on: 1) == 4)
    }

    @Test("another path's totals are not compared with the last one's")
    func aMoveStartsTheWindowAgain() throws {
        var governor = ParityGovernor<Int>()
        _ = governor.group(for: try sample(sent: 0, lost: 0), on: 1)
        #expect(governor.group(for: try sample(sent: 1_000_000, lost: 500_000, on: Self.otherPath), on: 1) == nil)
        #expect(governor.group(for: try sample(sent: 1_200_000, lost: 500_000, on: Self.otherPath), on: 1) == nil)
    }

    /// A new connection sends at the usual parity, whatever the last one had been told.
    @Test func aNewLinkIsToldAgain() throws {
        var governor = ParityGovernor<Int>()
        _ = try answers(&governor, readings: 2, lossPercent: 8)
        _ = governor.group(for: try sample(sent: 0, lost: 0), on: 2)
        #expect(governor.group(for: try sample(sent: 200_000, lost: 16_000), on: 2) == 4)
    }
}
