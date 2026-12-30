import Foundation
import Testing

@testable import RemoteCore

@Suite("The remembered NAT of this network")
struct NATMappingCacheTests {
    /// Measurements that end when the test says so, each with the answer it gives.
    private final class Probe: @unchecked Sendable {
        /// Guards `waiting` and `asked`.
        private let lock = NSLock()
        private var waiting: [CheckedContinuation<NATMapping, Never>] = []
        private var asked = 0
        var begun: Int { lock.withLock { asked } }

        func measure() async -> NATMapping {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    asked += 1
                    waiting.append(continuation)
                }
            }
        }

        func finishOldest(_ mapping: NATMapping) {
            let oldest = lock.withLock { waiting.isEmpty ? nil : waiting.removeFirst() }
            oldest?.resume(returning: mapping)
        }
    }

    private func make() -> (NATMappingCache, Probe) {
        let probe = Probe()
        return (NATMappingCache(measure: { await probe.measure() }), probe)
    }

    @Test("a network change during a measurement measures the new network, and the old answer is dropped")
    func aChangeDuringAMeasurement() async {
        let (cache, probe) = make()
        cache.refreshIfStale()
        #expect(await waitUntil(within: 5) { probe.begun == 1 })

        cache.invalidate()
        cache.refreshIfStale()
        #expect(await waitUntil(within: 5) { probe.begun == 2 }, "the new network was never measured")

        probe.finishOldest(.hard(portDelta: 1))
        probe.finishOldest(.easy)
        #expect(await waitUntil(within: 5) { cache.latest == .easy }, "\(String(describing: cache.latest))")
    }

    @Test("one network is measured once until the answer is half an hour old")
    func oneMeasurementAtATime() async {
        let (cache, probe) = make()
        cache.refreshIfStale()
        cache.refreshIfStale()
        #expect(await waitUntil(within: 5) { probe.begun == 1 })
        probe.finishOldest(.easy)
        #expect(await waitUntil(within: 5) { cache.latest == .easy })

        cache.refreshIfStale(now: Date().addingTimeInterval(NATMappingCache.maxAge - 60))
        cache.refreshIfStale(now: Date().addingTimeInterval(NATMappingCache.maxAge + 60))
        #expect(await waitUntil(within: 5) { probe.begun == 2 })
        #expect(probe.begun == 2)
        probe.finishOldest(.open)
        #expect(await waitUntil(within: 5) { cache.latest == .open })
    }
}
