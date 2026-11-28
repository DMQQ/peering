import Testing

@testable import RemoteCore

@Suite("Departing display")
struct DepartingDisplayTests {
    @Test("a named display is chosen even when the pointer is elsewhere")
    func namedDisplayWins() {
        #expect(DepartingDisplay.choose(available: [1, 2], requested: 2, pointer: 1) == 2)
    }

    @Test("a named display that is not connected is not replaced by another")
    func unknownNamedDisplayIsSkipped() {
        #expect(DepartingDisplay.choose(available: [1, 2], requested: 9, pointer: 1) == nil)
    }

    @Test("a relative step takes the display under the pointer")
    func relativeStepFollowsPointer() {
        #expect(DepartingDisplay.choose(available: [1, 2], requested: nil, pointer: 2) == 2)
    }

    @Test("a relative step falls back to the first display when the pointer's is not listed")
    func relativeStepFallsBack() {
        #expect(DepartingDisplay.choose(available: [4, 5], requested: nil, pointer: 9) == 4)
    }

    @Test("with no displays nothing is chosen")
    func noDisplays() {
        #expect(DepartingDisplay.choose(available: [], requested: nil, pointer: 1) == nil)
        #expect(DepartingDisplay.choose(available: [], requested: 1, pointer: 1) == nil)
    }
}
