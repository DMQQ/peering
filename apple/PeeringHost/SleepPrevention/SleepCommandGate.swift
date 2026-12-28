import Foundation
import PeeringKit

/// The silent `pmset disablesleep` commands running now. A quit closes it and waits them out, so its restore is the last command.
///
/// One that landed after the restore left sleep disabled with the claim already given up, and the next launch read that as somebody else's setting and never undid it.
/// `commands` is guarded by `condition`.
final class SleepCommandGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var commands = CommandDrain()

    /// Nil when a quit has closed the gate: the command was not run.
    func run<Result>(_ command: () -> Result) -> Result? {
        guard condition.withLock({ commands.begin() }) else { return nil }
        defer {
            condition.withLock {
                commands.end()
                condition.broadcast()
            }
        }
        return command()
    }

    /// Bounded: a `sudo` that never returns must not keep the quit from its restore. False when one is still running after the wait, and can land after the restore.
    func closeAndWait(upTo seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        return condition.withLock {
            commands.close()
            while !commands.isIdle, condition.wait(until: deadline) {}
            return commands.isIdle
        }
    }
}
