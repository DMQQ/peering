import Foundation
import RemoteCore

@testable import PeeringKit

/// One Mac's lifecycle moved by real wires: each wire's phases come back to it under the number of the dial that made the wire, as `MacSession.apply(phase:ofDial:)` feeds them.
final class PhoneLifecycle: @unchecked Sendable {
    /// Guards `lifecycle` and `wires`.
    private let lock = NSLock()
    private var lifecycle = SessionLifecycle()
    private var wires: [Int: ClientSession] = [:]

    func read<T>(_ body: (SessionLifecycle) -> T) -> T {
        lock.withLock { body(lifecycle) }
    }

    @discardableResult
    func send(_ event: SessionLifecycle.Event) -> [SessionLifecycle.Effect] {
        lock.withLock { lifecycle.handle(event, at: SessionLifecycle.Moment(instant: .now, date: Date())) }
    }

    /// The dial `event` makes the lifecycle ask for.
    func dial(askedBy event: SessionLifecycle.Event) -> SessionLifecycle.Dial? {
        for case .dial(let dial) in send(event) { return dial }
        return nil
    }

    func makeWire(for dial: SessionLifecycle.Dial, on bench: ScriptedMacBench) -> ClientSession {
        let wire = bench.makeWire { [weak self] event in
            guard let self, case .phase(let phase) = event else { return }
            var failure: SessionLifecycle.Failure?
            if case .failed = phase, let wire = lock.withLock({ self.wires[dial.number] }) {
                failure = SessionLifecycle.Failure(reason: wire.failureReason, cause: wire.failureCause)
            }
            send(.wire(phase, dial: dial.number, failure: failure))
        }
        lock.withLock { wires[dial.number] = wire }
        return wire
    }
}
