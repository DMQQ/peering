import Foundation

/// The latest ``NATMapping`` of this device's network, so events can carry it without each one asking the STUN servers. Guarded by `lock`.
public final class NATMappingCache: @unchecked Sendable {
    public static let shared = NATMappingCache()

    private let measure: @Sendable () async -> NATMapping
    private let lock = NSLock()
    private var mapping: NATMapping?
    private var measuredAt: Date?
    /// The generation being measured, nil when none is.
    private var measuring: Int?
    /// Bumped by a network change, so a measurement begun on the old network is not stored.
    private var generation = 0

    /// A network change makes the old answer wrong, and NATs rarely change otherwise.
    static let maxAge: TimeInterval = 30 * 60

    init(measure: @escaping @Sendable () async -> NATMapping = { await NATProbe.run() }) {
        self.measure = measure
    }

    public var latest: NATMapping? { lock.withLock { mapping } }

    /// Measures again unless the answer is fresh or this network is already being measured.
    public func refreshIfStale(now: Date = Date()) {
        let started = lock.withLock { () -> Int? in
            guard measuring != generation, measuredAt.map({ now.timeIntervalSince($0) >= Self.maxAge }) ?? true else { return nil }
            measuring = generation
            return generation
        }
        guard let started else { return }
        Task {
            let measured = await measure()
            lock.withLock {
                guard generation == started else { return }
                measuring = nil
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
