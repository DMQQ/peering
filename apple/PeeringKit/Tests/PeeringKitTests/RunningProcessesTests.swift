import Testing

@testable import PeeringKit

@Suite("Quit ends every process still running, and from then on none starts")
struct RunningProcessesTests {
    private func neverExited(_ process: Int) -> Bool { false }

    @Test func beforeQuitAProcessMayStartAndIsKeptToBeEnded() {
        var processes = RunningProcesses<Int>()
        #expect(processes.acceptsLaunches)
        let firstKept = processes.started(1, hasExited: neverExited)
        let secondKept = processes.started(2, hasExited: neverExited)
        let toEnd = processes.beginQuit()
        #expect(firstKept)
        #expect(secondKept)
        #expect(toEnd == [1, 2])
    }

    @Test func aProcessSeenToHaveExitedIsDroppedWhenTheNextOneStarts() {
        var processes = RunningProcesses<Int>()
        _ = processes.started(1, hasExited: neverExited)
        _ = processes.started(2, hasExited: neverExited)
        _ = processes.started(3, hasExited: { $0 == 1 })
        #expect(processes.running == [2, 3])
    }

    /// The turn a quit ends reports itself finished, and the chat's next queued message is then sent to a host that is leaving.
    @Test func onceQuitHasBegunNothingStarts() {
        var processes = RunningProcesses<Int>()
        _ = processes.started(1, hasExited: neverExited)
        _ = processes.beginQuit()
        #expect(!processes.acceptsLaunches)
    }

    /// It was allowed before the quit began and launched after the quit had read the list, so only its launcher can end it.
    @Test func aProcessLaunchedWhileQuitBeganIsRefusedAndNotKept() {
        var processes = RunningProcesses<Int>()
        _ = processes.started(1, hasExited: neverExited)
        #expect(processes.acceptsLaunches)
        _ = processes.beginQuit()
        let kept = processes.started(2, hasExited: neverExited)
        #expect(!kept)
        #expect(processes.running == [1])
    }

    @Test func aQuitWithNothingRunningStillClosesTheDoor() {
        var processes = RunningProcesses<Int>()
        let toEnd = processes.beginQuit()
        let kept = processes.started(1, hasExited: neverExited)
        #expect(toEnd.isEmpty)
        #expect(!processes.acceptsLaunches)
        #expect(!kept)
    }
}
