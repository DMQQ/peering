import Foundation
import Testing

@testable import RemoteCore

@Suite("Back pressure on a long send")
struct SendWindowTests {
    @Test func admitsUntilTheLimitThenWaits() {
        var state = SendWindowState(limit: 100)
        #expect(state.reserve(60) == .admitted)
        #expect(state.reserve(40) == .admitted)
        #expect(state.reserve(1) == .wait)
    }

    @Test func completionMakesRoom() {
        var state = SendWindowState(limit: 100)
        _ = state.reserve(100)
        state.complete(50, errorText: nil)
        #expect(state.reserve(50) == .admitted)
    }

    @Test func aPieceLargerThanTheWindowStillGoesWhenNothingIsInFlight() {
        var state = SendWindowState(limit: 10)
        #expect(state.reserve(50) == .admitted)
        #expect(state.reserve(1) == .wait)
    }

    @Test func aSendErrorRefusesEveryLaterReservation() {
        var state = SendWindowState(limit: 100)
        _ = state.reserve(10)
        state.complete(10, errorText: "broken pipe")
        #expect(state.reserve(1) == .refused(SendWindowFailure.failed("broken pipe")))
    }

    @Test func cancellationIsDistinguishableFromAnError() {
        var state = SendWindowState(limit: 100)
        state.cancel()
        guard case .refused(let failure) = state.reserve(1) else {
            Issue.record("expected a refusal")
            return
        }
        #expect(failure.isCancelled)
    }

    @Test func theFirstFailureIsTheOneKept() {
        var state = SendWindowState(limit: 100)
        state.complete(0, errorText: "first")
        state.complete(0, errorText: "second")
        #expect(state.failure == .failed("first"))
    }

    @Test func reservationWithinTheLimitReturnsWithoutWaiting() async throws {
        let window = SendWindow(limit: 100)
        try await window.reserve(60)
        try await window.reserve(40)
    }

    @available(macOS 15, iOS 18, *)
    @Test func aReservationThatHadToWaitIsAdmittedOnceBytesComplete() async throws {
        let window = SendWindow(limit: 100)
        try await window.reserve(100)
        let executor = DrainingExecutor()
        let admitted = Counter()
        let waiting = Task(executorPreference: executor) {
            try await window.reserve(50)
            admitted.add()
        }
        await executor.drained()
        #expect(admitted.value == 0, "nothing had completed yet")
        window.complete(100, error: nil)
        try await waiting.value
        #expect(admitted.value == 1)
    }

    @available(macOS 15, iOS 18, *)
    @Test func cancellingTheWaitingTaskEndsTheWaitWithCancellationError() async throws {
        let window = SendWindow(limit: 10)
        try await window.reserve(10)
        let executor = DrainingExecutor()
        let waiting = Task(executorPreference: executor) { try await window.reserve(5) }
        await executor.drained()
        waiting.cancel()
        await #expect(throws: CancellationError.self) { try await waiting.value }
    }

    @Test func aWindowCancelIsASendWindowFailureThatSaysCancelled() async throws {
        let window = SendWindow(limit: 10)
        window.cancel()
        await #expect(throws: SendWindowFailure.cancelled) { try await window.reserve(1) }
    }

    @available(macOS 15, iOS 18, *)
    @Test func cancelFailsAWaitingReservation() async throws {
        let window = SendWindow(limit: 10)
        try await window.reserve(10)
        let executor = DrainingExecutor()
        let waiting = Task(executorPreference: executor) { try await window.reserve(5) }
        await executor.drained()
        window.cancel()
        await #expect(throws: SendWindowFailure.cancelled) { try await waiting.value }
    }
}

/// Runs a task's work on one queue and says when none is left, which for a task that has not finished means it is suspended. A plain `Task` may not have reached the wait yet when the test goes on.
@available(macOS 15, iOS 18, *)
private final class DrainingExecutor: TaskExecutor {
    private let queue = DispatchQueue(label: "test.draining-executor")
    private let work = DispatchGroup()

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async(group: work) { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }

    func drained() async {
        await withCheckedContinuation { continuation in work.notify(queue: queue) { continuation.resume() } }
    }
}
