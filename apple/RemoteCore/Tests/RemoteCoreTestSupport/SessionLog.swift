import Foundation
import RemoteCore

public final class SessionLog: @unchecked Sendable {
    /// Guards `events` and `failureWaiters`.
    private let lock = NSLock()
    private var events: [ClientSession.Event] = []

    private var failureWaiters: [CheckedContinuation<String, Never>] = []

    public init() {}

    public func record(_ event: ClientSession.Event) {
        let (waiters, message): ([CheckedContinuation<String, Never>], String?) = lock.withLock {
            events.append(event)
            guard let message = failureLocked else { return ([], nil) }
            defer { failureWaiters = [] }
            return (failureWaiters, message)
        }
        // Resumed after the lock is released: a continuation must not run while the log is held.
        if let message { waiters.forEach { $0.resume(returning: message) } }
    }

    /// The failure, waiting for it if the session has not emitted it yet: `connect` can return before the event is delivered when the machine is busy.
    public func awaitFailure() async -> String {
        await withCheckedContinuation { waiter in
            let known: String? = lock.withLock {
                if let message = failureLocked { return message }
                failureWaiters.append(waiter)
                return nil
            }
            if let known { waiter.resume(returning: known) }
        }
    }

    public var hasFailed: Bool { lock.withLock { failureLocked != nil } }

    private var failureLocked: String? {
        for case .phase(.failed(let message)) in events.reversed() { return message }
        return nil
    }

    public var handovers: [HandoverReport] {
        lock.withLock {
            events.compactMap { if case .handover(let report) = $0 { return report } else { return nil } }
        }
    }

    public var relayRemaining: [UInt64] {
        lock.withLock {
            events.compactMap { if case .relayRemaining(let seconds) = $0 { return seconds } else { return nil } }
        }
    }

    public var fileOffers: [FileOffer] {
        lock.withLock {
            events.compactMap { if case .fileOffer(let offer) = $0 { return offer } else { return nil } }
        }
    }

    public var hosts: [ServerHello] {
        lock.withLock {
            events.compactMap { if case .host(let hello) = $0 { return hello } else { return nil } }
        }
    }

    public var hostAddresses: [[String]] {
        lock.withLock {
            events.compactMap { if case .hostAddresses(let addresses) = $0 { return addresses } else { return nil } }
        }
    }

    /// Everything recorded, in the order it arrived, for a test about what came before what.
    public var all: [ClientSession.Event] { lock.withLock { events } }

    public var phases: [ClientSession.Phase] {
        lock.withLock {
            events.compactMap { if case .phase(let phase) = $0 { return phase } else { return nil } }
        }
    }

    public var notes: [String] {
        lock.withLock {
            events.compactMap { if case .note(let text) = $0 { return text } else { return nil } }
        }
    }

    public var failure: String? {
        for phase in phases.reversed() {
            if case .failed(let message) = phase { return message }
        }
        return nil
    }

    public var stalls: [Bool] {
        lock.withLock {
            events.compactMap { if case .linkStalled(let stalled) = $0 { return stalled } else { return nil } }
        }
    }

    public var latencies: [Double] {
        lock.withLock {
            events.compactMap { if case .latency(let milliseconds) = $0 { return milliseconds } else { return nil } }
        }
    }

    public var isReady: Bool { phases.contains(.ready) }

    public var confirmingCode: String? {
        for phase in phases.reversed() {
            if case .confirming(let code) = phase { return code }
        }
        return nil
    }

    public func wait(within seconds: TimeInterval = 10, until condition: (SessionLog) -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition(self) { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition(self)
    }
}
