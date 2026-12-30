import Foundation
import PeeringKit
import RemoteCore
import os

private let rateLog = Logger(subsystem: "pl.dmq.peering.host", category: "encoder")

extension VideoCoordinator {
    private static let rateInterval: DispatchTimeInterval = .milliseconds(500)
    /// Where a new QUIC client starts, before the link is measured: 12 Mbit/s flooded a phone network for the first seconds of every relayed session. A fast link's capacity estimate lifts it within a second.
    private static let startingKbps = 3_000

    /// Over QUIC, sets the picture's bitrate twice a second from what the link is measured to carry. Without a QUIC client it holds nothing, and the client's own figure applies.
    func startRateGovernor() {
        rateTimer.schedule(deadline: .now() + Self.rateInterval, repeating: Self.rateInterval)
        rateTimer.setEventHandler { [weak self] in self?.governRate() }
        rateTimer.resume()
    }

    private func governRate() {
        guard let link = streamer.quicLink, link.isEstablished, let sample = link.pathSample else {
            let wasGoverning = lock.withLock { rate.linkGone() }
            if wasGoverning { applyStreamShape() }
            return
        }
        governParity(of: link, sample: sample)
        let reading = QuicRateGovernor.Reading(
            ceilingKbps: askedBitrateKbps,
            backlogBytes: link.datagramBacklogBytes,
            deliveryRateBytesPerSecond: sample.deliveryRateBytesPerSecond,
            bandwidthBytesPerSecond: sample.bandwidthBytesPerSecond,
            roundTrip: sample.roundTrip,
            minimumRoundTrip: sample.minimumRoundTrip
        )
        let floor = streamer.pictureFloorKbps
        let changed = lock.withLock {
            rate.govern(reading, on: ObjectIdentifier(link), startingKbps: Self.startingKbps, floorKbps: floor)
        }
        logStallIfHeld(reading, sample: sample)
        guard let changed else { return }
        rateLog.notice("link carries the picture at \(changed, privacy: .public) kbps · backlog \(reading.backlogBytes, privacy: .public) B · delivered \(sample.deliveryRateBytesPerSecond * 8 / 1000, privacy: .public) kbps · rtt \(Self.milliseconds(sample.roundTrip), privacy: .public) ms (min \(Self.milliseconds(sample.minimumRoundTrip), privacy: .public))")
        applyStreamShape()
    }

    private func governParity(of link: QuicFrameLink, sample: QuicConnection.PathSample) {
        guard let group = lock.withLock({ parity.group(for: sample, on: ObjectIdentifier(link)) }) else { return }
        link.setParityGroup(group)
        rateLog.notice("one repair datagram for every \(group, privacy: .public) of picture · lost \(sample.lostBytes, privacy: .public) of \(sample.sentBytes, privacy: .public) B so far")
    }

    /// A rate far under what was asked is silent in the log between changes, which hid an 80 s stretch at the floor.
    private func logStallIfHeld(_ reading: QuicRateGovernor.Reading, sample: QuicConnection.PathSample) {
        guard let held = lock.withLock({ rate.governed }),
              held.targetKbps * 2 < reading.ceilingKbps, held.decisionCount % 20 == 0
        else { return }
        rateLog.notice("picture held at \(held.targetKbps, privacy: .public) kbps of \(reading.ceilingKbps, privacy: .public) · backlog \(reading.backlogBytes, privacy: .public) B · rtt \(Self.milliseconds(sample.roundTrip), privacy: .public) ms (min \(Self.milliseconds(sample.minimumRoundTrip), privacy: .public))")
    }

    private static func milliseconds(_ duration: Duration) -> Int64 {
        duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000
    }
}
