import Foundation
import Testing

@testable import PeeringKit

@Suite("URL command gate")
struct URLCommandGateTests {
    private func unlocked() -> URLCommandGate {
        var gate = URLCommandGate()
        _ = gate.setLocked(false)
        return gate
    }

    @Test("a command arriving before the lock is lifted is held, then returned on unlock")
    func heldUntilUnlock() {
        var gate = URLCommandGate()
        #expect(gate.submit(.endShells, hasLiveSession: false, hasLiveShells: true) == nil)
        #expect(gate.confirming == nil)
        #expect(gate.setLocked(false) == .endShells)
        #expect(gate.setLocked(false) == nil)
    }

    @Test("an ending command asks first and runs only when confirmed")
    func confirmRuns() {
        var gate = unlocked()
        #expect(gate.submit(.disconnect, hasLiveSession: true, hasLiveShells: false) == nil)
        #expect(gate.confirming == .disconnect)
        #expect(gate.confirm() == .disconnect)
        #expect(gate.confirming == nil)
    }

    @Test("the lock coming up clears a pending confirmation so it cannot be accepted behind the lock")
    func lockClearsConfirmation() {
        var gate = unlocked()
        _ = gate.submit(.disconnect, hasLiveSession: true, hasLiveShells: false)
        _ = gate.setLocked(true)
        #expect(gate.confirming == nil)
        #expect(gate.confirm() == nil)
    }

    @Test("a command confirmed after the lock came up performs nothing and is not held")
    func confirmWhileLockedPerformsNothing() {
        var gate = unlocked()
        _ = gate.submit(.endShells, hasLiveSession: false, hasLiveShells: true)
        _ = gate.setLocked(true)
        #expect(gate.confirm() == nil)
        #expect(gate.setLocked(false) == nil)
    }

    /// The Shortcuts connect intent once dialled straight past the app lock; it now goes through this gate.
    @Test("a connect from behind the lock waits for the unlock")
    func connectHeldBehindTheLock() {
        var gate = URLCommandGate()
        let connect = URLCommand.connect(hostID: "studio")
        #expect(gate.submit(connect, hasLiveSession: false, hasLiveShells: false) == nil)
        #expect(gate.setLocked(false) == connect)
    }

    @Test("a connect with nothing open runs at once")
    func connectRunsWhenUnlocked() {
        var gate = unlocked()
        let connect = URLCommand.connect(hostID: nil)
        #expect(gate.submit(connect, hasLiveSession: false, hasLiveShells: false) == connect)
        #expect(gate.confirming == nil)
    }

    @Test("a connect over a live session asks first")
    func connectOverALiveSessionAsks() {
        var gate = unlocked()
        let connect = URLCommand.connect(hostID: "studio")
        #expect(gate.submit(connect, hasLiveSession: true, hasLiveShells: false) == nil)
        #expect(gate.confirming == connect)
    }

    @Test("cancelling drops the confirmation")
    func cancel() {
        var gate = unlocked()
        _ = gate.submit(.endShells, hasLiveSession: false, hasLiveShells: true)
        gate.cancelConfirmation()
        #expect(gate.confirm() == nil)
    }
}
