import Testing

@testable import PeeringKit

@Suite("A launched application is switched to once, when it has a window")
struct LaunchedSourceWaitTests {
    private let start = ContinuousClock.now

    private func look(_ index: Int) -> ContinuousClock.Instant {
        start + LaunchedSourceWait.interval * index
    }

    @Test func anApplicationWithoutAWindowIsWaitedForAndNotSwitchedTo() {
        var wait = LaunchedSourceWait(startedAt: start)
        let steps = (0..<10).map { wait.look(.notCapturable, at: look($0)) }
        #expect(steps == Array(repeating: .wait, count: 10))
    }

    @Test func aWindowThatAppearsOnALaterLookIsSwitchedToExactlyOnce() {
        var wait = LaunchedSourceWait(startedAt: start)
        var steps: [LaunchedSourceWait.Step] = []
        for index in 0..<12 {
            steps.append(wait.look(index < 4 ? .notCapturable : .capturable, at: look(index)))
        }
        #expect(steps.firstIndex(of: .switchNow) == 4)
        #expect(steps.filter { $0 == .switchNow }.count == 1)
        #expect(steps.prefix(4) == [.wait, .wait, .wait, .wait])
    }

    @Test func anApplicationThatNeverGetsAWindowIsGivenUpOnAtTheDeadline() {
        var wait = LaunchedSourceWait(startedAt: start)
        let lastInTime = wait.look(.notCapturable, at: start + LaunchedSourceWait.patience - .milliseconds(1))
        let atDeadline = wait.look(.notCapturable, at: start + LaunchedSourceWait.patience)
        #expect(lastInTime == .wait)
        #expect(atDeadline == .giveUp)
    }

    /// The phone has stopped waiting for the launch by then, so a switch would be a jump nobody asked for.
    @Test func aWindowThatAppearsAfterTheWaitWasGivenUpIsNotSwitchedTo() {
        var wait = LaunchedSourceWait(startedAt: start)
        _ = wait.look(.notCapturable, at: start + LaunchedSourceWait.patience)
        let late = wait.look(.capturable, at: start + LaunchedSourceWait.patience + .seconds(1))
        #expect(late == .giveUp)
    }

    @Test func aSourceOnlyAStartCanJudgeIsTriedOnce() {
        var wait = LaunchedSourceWait(startedAt: start)
        let first = wait.look(.unknown, at: look(0))
        let second = wait.look(.unknown, at: look(1))
        #expect(first == .switchNow)
        #expect(second == .giveUp)
    }
}
