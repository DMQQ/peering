import Foundation

extension ClientSession {
    /// Everything the session leaves running, kept so its ending can cancel it: left running, each woke into whatever the session had become.
    struct AttemptTasks {
        var pings: Task<Void, Never>?
        var pictureWatch: Task<Void, Never>?
        /// The path mover's loop. See ``PathState/mover``.
        var directPath: Task<Void, Never>?
        var handshakeDeadline: Task<Void, Never>?
        var answerCheck: Task<Void, Never>?
        var carryOver: Task<Void, Never>?
        var relayPreparation: Task<Void, Never>?

        mutating func takeAll() -> [Task<Void, Never>] {
            defer { self = AttemptTasks() }
            return [pings, pictureWatch, directPath, handshakeDeadline, answerCheck, carryOver, relayPreparation].compactMap { $0 }
        }
    }

    /// Keeps `task` where the session's ending will find it, cancelling the one it replaces, or cancels it at once when the session has already ended.
    func keep(_ task: Task<Void, Never>, as slot: WritableKeyPath<AttemptTasks, Task<Void, Never>?>) {
        let (replaced, isCurrent) = lock.withLock { () -> (Task<Void, Never>?, Bool) in
            guard lifecycle.isLive else { return (nil, false) }
            defer { tasks[keyPath: slot] = task }
            return (tasks[keyPath: slot], true)
        }
        replaced?.cancel()
        if !isCurrent { task.cancel() }
    }

    /// What a session leaves behind when it ends: taken out under `lock`, cancelled and reported after it is released.
    struct EndedAttempt {
        let control: ClientConnection?
        let tasks: [Task<Void, Never>]
        /// A move onto the relay that the ending cut short.
        let handover: HandoverReport?
        /// The step that ended the session, for the phase it announces.
        let outcome: ClientLifecycle.Outcome

        func cancelTasks() {
            for task in tasks { task.cancel() }
        }

        func cancelConnection() {
            control?.cancel()
        }
    }

    /// The one teardown: takes the ending `step`, the tasks and the connection, or returns nil when the session cannot end that way (it already has). Call with `lock` held and act on the result after releasing it.
    /// Nothing else is reset: the session is never dialled again, and what it learnt stays for the app to read.
    func endAttemptLocked(by step: ClientLifecycle.Step) -> EndedAttempt? {
        let outcome = lifecycle.take(step)
        guard outcome.wasTaken else { return nil }
        let handover = settleHandoverLocked(.sessionEnded, now: Self.monotonicNow())
        // In the same critical section as the step, so the ending keeps its place among the phases. The move it cut short goes first: the app files it under the session the phase is about to end.
        if let handover { enqueue(.handover(handover)) }
        if let phase = outcome.announces { enqueue(.phase(phase)) }
        // Nothing follows a disconnect, so the stream ends with it. A failure does not end it: the disconnect of a failed session is still reported.
        if step == .disconnect { eventQueue.finish() }
        let ended = EndedAttempt(control: control, tasks: tasks.takeAll(), handover: handover, outcome: outcome)
        control = nil
        path.dropMover()
        pairing = nil
        return ended
    }
}
