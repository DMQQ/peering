import Foundation
import Testing
import os

@testable import PeeringKit

/// The host's own gate, on real threads: `SharedSources/SleepCommandGate.swift` is a link to the file the app compiles.
@Suite("The quit's restore of the sleep setting comes after every silent change begun before it")
struct SleepCommandGateTests {
    /// A schedule turn-on running when the quit starts. The command is let finish only once the gate is seen closed, so a close that did not wait would return with it still running.
    @Test func aChangeRunningAtTheQuitHasLandedBeforeTheWaitReturns() {
        let gate = SleepCommandGate()
        let began = DispatchSemaphore(value: 0)
        let mayFinish = DispatchSemaphore(value: 0)
        let landed = OSAllocatedUnfairLock(initialState: false)

        Thread.detachNewThread {
            _ = gate.run {
                began.signal()
                mayFinish.wait()
                landed.withLock { $0 = true }
            }
        }
        began.wait()
        Thread.detachNewThread {
            while gate.run({}) != nil { sched_yield() }
            mayFinish.signal()
        }

        let drained = gate.closeAndWait(upTo: 60)

        #expect(drained)
        #expect(landed.withLock { $0 })
    }

    @Test func aChangeAskedForAfterTheQuitIsNotRun() {
        let gate = SleepCommandGate()
        let drained = gate.closeAndWait(upTo: 60)
        #expect(drained)

        var ran = false
        let outcome: Bool? = gate.run {
            ran = true
            return true
        }

        #expect(outcome == nil)
        #expect(!ran)
    }

    /// The wait is bounded, and the quit is told the change is still out there.
    @Test func aChangeThatDoesNotReturnIsReportedAsStillRunningOnceTheWaitIsUp() {
        let gate = SleepCommandGate()
        let began = DispatchSemaphore(value: 0)
        let mayFinish = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)

        Thread.detachNewThread {
            _ = gate.run {
                began.signal()
                mayFinish.wait()
            }
            finished.signal()
        }
        began.wait()

        let drained = gate.closeAndWait(upTo: 0.01)
        #expect(!drained)

        mayFinish.signal()
        finished.wait()
    }

    /// The administrator dialog's gate: a dialog may never be answered, so the quit only asks, and a change behind one is still counted and nothing new starts.
    @Test func aQuitThatWaitsNoTimeIsStillToldOfAChangeBehindAnOpenDialog() {
        let gate = SleepCommandGate()
        let began = DispatchSemaphore(value: 0)
        let answered = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)

        Thread.detachNewThread {
            _ = gate.run {
                began.signal()
                answered.wait()
            }
            finished.signal()
        }
        began.wait()

        #expect(!gate.closeAndWait(upTo: 0))
        #expect(gate.run { true } == nil)

        answered.signal()
        finished.wait()
        #expect(gate.closeAndWait(upTo: 0))
    }
}
