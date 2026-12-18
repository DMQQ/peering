import Testing

@testable import PeeringKit

@Suite("An application's capture is rebuilt when its windows change")
struct ApplicationWindowWatchTests {
    private let start = ContinuousClock.now

    private func watching(_ windows: Set<UInt32>) -> ApplicationWindowWatch {
        var watch = ApplicationWindowWatch()
        _ = watch.observe(processID: 7, windows: windows, at: start)
        return watch
    }

    @Test func theFirstLookOnlyRecordsTheWindows() {
        var watch = ApplicationWindowWatch()
        let look1 = watch.observe(processID: 7, windows: [1], at: start)
        #expect(!look1)
    }

    @Test func aNewWindowRebuildsOnTheSecondLookAtTheSameSet() {
        var watch = watching([1])
        let look2 = watch.observe(processID: 7, windows: [1, 2], at: start + .seconds(1))
        #expect(!look2)
        let look3 = watch.observe(processID: 7, windows: [1, 2], at: start + .seconds(2))
        #expect(look3)
    }

    @Test func aWindowThatFlashesOpenAndShutRebuildsNothing() {
        var watch = watching([1])
        let look4 = watch.observe(processID: 7, windows: [1, 2], at: start + .seconds(1))
        #expect(!look4)
        let look5 = watch.observe(processID: 7, windows: [1], at: start + .seconds(2))
        #expect(!look5)
        let look6 = watch.observe(processID: 7, windows: [1], at: start + .seconds(3))
        #expect(!look6)
    }

    @Test func aClosedWindowRebuildsToo() {
        var watch = watching([1, 2])
        _ = watch.observe(processID: 7, windows: [2], at: start + .seconds(1))
        let look7 = watch.observe(processID: 7, windows: [2], at: start + .seconds(2))
        #expect(look7)
    }

    @Test func rebuildsAreSpacedSoABusyAppDoesNotRestartTheStreamEverySecond() {
        var watch = watching([1])
        _ = watch.observe(processID: 7, windows: [1, 2], at: start + .seconds(1))
        let look8 = watch.observe(processID: 7, windows: [1, 2], at: start + .seconds(2))
        #expect(look8)
        _ = watch.observe(processID: 7, windows: [1, 2, 3], at: start + .seconds(3))
        let look9 = watch.observe(processID: 7, windows: [1, 2, 3], at: start + .seconds(4))
        #expect(!look9)
        let look10 = watch.observe(processID: 7, windows: [1, 2, 3], at: start + .seconds(5))
        #expect(look10)
    }

    @Test func noWindowsAtAllIsLeftToTheCapturesOwnRecovery() {
        var watch = watching([1])
        _ = watch.observe(processID: 7, windows: [], at: start + .seconds(1))
        let look11 = watch.observe(processID: 7, windows: [], at: start + .seconds(2))
        #expect(!look11)
    }

    @Test func anotherApplicationStartsFresh() {
        var watch = watching([1])
        let look12 = watch.observe(processID: 9, windows: [5, 6], at: start + .seconds(1))
        #expect(!look12)
        let look13 = watch.observe(processID: 9, windows: [5, 6], at: start + .seconds(2))
        #expect(!look13)
    }
}
