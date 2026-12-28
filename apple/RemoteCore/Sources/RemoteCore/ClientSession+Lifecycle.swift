import Foundation

extension ClientSession {
    /// Takes `step` under `lock`, running `change` in the same critical section if the step is allowed, so what a step writes cannot land on a session that has moved on.
    /// The caller hands the outcome to ``announce(_:)`` once it holds nothing.
    func take(_ step: ClientLifecycle.Step, _ change: () -> Void = {}) -> ClientLifecycle.Outcome {
        lock.withLock {
            let outcome = lifecycle.take(step)
            if outcome.wasTaken { change() }
            return outcome
        }
    }

    /// Reports the phase a step produced, the only place a phase is emitted. Never with `lock` held.
    func announce(_ outcome: ClientLifecycle.Outcome) {
        guard let phase = outcome.announces else { return }
        emit(.phase(phase))
        lock.withLock { phaseWatch }?.yield()
    }
}
