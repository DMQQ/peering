import Foundation
import RemoteCore
import PeeringKit
import os

private let loadLog = Logger(subsystem: "pl.dmq.peering.host", category: "encoder")

extension VideoCoordinator {
    /// Once a second from the host's sampler: lowers the frame rate while the Mac is on battery, in Low Power Mode, hot, or too busy to encode in time, and lifts it when that passes.
    func checkHostLoad(_ conditions: HostLoadPolicy.Conditions) {
        let (streaming, requested) = lock.withLock { (audience.served != nil, rate.requestedFramesPerSecond) }
        let reading = HostLoadMonitor.Reading(
            conditions: conditions,
            streaming: streaming,
            requestedFramesPerSecond: requested,
            timings: pipeline.takeEncodeTimings()
        )
        let (change, slowLine) = hostLoad.observe(reading)
        if let slowLine { loadLog.notice("\(slowLine, privacy: .public)") }
        guard let change else { return }
        loadLog.notice("frame rate limit from this Mac's load: \(change.map { "\($0) fps" } ?? "none", privacy: .public) · battery \(conditions.onBattery, privacy: .public), low power \(conditions.lowPowerMode, privacy: .public), thermal \(conditions.thermal.rawValue, privacy: .public)")
        applyStreamShape()
    }
}
