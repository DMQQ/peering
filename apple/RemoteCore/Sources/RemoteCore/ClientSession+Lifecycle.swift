import Foundation

extension ClientSession {
    /// Takes `step` under `lock`, running `change` in the same critical section if the step is allowed, so what a step writes cannot land on a session that has moved on.
    /// The phase it produced is queued for ``events`` there too: queued after the lock is released, two threads' phases could be read in the other order from the steps that made them.
    /// The caller hands the outcome to ``announce(_:)`` once it holds nothing.
    func take(_ step: ClientLifecycle.Step, _ change: () -> Void = {}) -> ClientLifecycle.Outcome {
        lock.withLock {
            let outcome = lifecycle.take(step)
            if outcome.wasTaken { change() }
            if let phase = outcome.announces { enqueue(.phase(phase)) }
            return outcome
        }
    }

    /// Tells ``onEvent`` the phase a step produced, which ``events`` already holds. Never with `lock` held.
    func announce(_ outcome: ClientLifecycle.Outcome) {
        guard let phase = outcome.announces else { return }
        onEvent(.phase(phase))
        lock.withLock { phaseWatch }?.yield()
    }
}
