import Foundation

/// The latest ``NATMapping`` of this device's network, so events can carry it without each one asking the STUN servers. Guarded by `lock`.
public final class NATMappingCache: @unchecked Sendable {
    public static let shared = NATMappingCache()

    private let lock = NSLock()
    private var mapping: NATMapping?
    private var measuredAt: Date?
    private var running = false
    /// Bumped by a network change, so a measurement begun on the old network is not stored.
    private var generation = 0

    /// A network change makes the old answer wrong, and NATs rarely change otherwise.
    static let maxAge: TimeInterval = 30 * 60

    public var latest: NATMapping? { lock.withLock { mapping } }

    /// Measures again unless the answer is fresh or a measurement is already under way.
    public func refreshIfStale(now: Date = Date()) {
        let started = lock.withLock { () -> Int? in
            guard !running, measuredAt.map({ now.timeIntervalSince($0) >= Self.maxAge }) ?? true else { return nil }
            running = true
            return generation
        }
        guard let started else { return }
        Task {
            let measured = await NATProbe.run()
            lock.withLock {
                running = false
                guard generation == started else { return }
                mapping = measured
                measuredAt = Date()
            }
        }
    }

    /// The network changed: the next refresh measures, and until then nothing stale is reported.
    public func invalidate() {
        lock.withLock {
            mapping = nil
            measuredAt = nil
            generation += 1
        }
    }
}
