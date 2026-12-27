import Testing

@testable import RemoteCore

@Suite("Log change gate")
struct LogChangeGateTests {
    private let start = ContinuousClock.now

    @Test func theFirstValueIsLogged() {
        var gate = LogChangeGate<String>()
        let answer1 = gate.passes("wifi", at: start)
        #expect(answer1)
    }

    @Test func aValueThatDidNotChangeIsNotLoggedAgain() {
        var gate = LogChangeGate<String>()
        _ = gate.passes("wifi", at: start)
        let answer2 = gate.passes("wifi", at: start + .seconds(1))
        #expect(!answer2)
        let answer3 = gate.passes("wifi", at: start + .seconds(3600))
        #expect(!answer3)
    }

    @Test func aChangedValueIsLogged() {
        var gate = LogChangeGate<String>()
        _ = gate.passes("wifi", at: start)
        let answer4 = gate.passes("cellular", at: start + .seconds(1))
        #expect(answer4)
        let answer5 = gate.passes("wifi", at: start + .seconds(2))
        #expect(answer5)
    }

    @Test("with a longest silence, an unchanged value is said again once that long has passed since it was last said")
    func anUnchangedValueIsRepeatedAfterTheLongestSilence() {
        var gate = LogChangeGate<Int>(repeatingAfter: .seconds(60))
        _ = gate.passes(4, at: start)
        let answer6 = gate.passes(4, at: start + .seconds(59))
        #expect(!answer6)
        let answer7 = gate.passes(4, at: start + .seconds(60))
        #expect(answer7)
        let answer8 = gate.passes(4, at: start + .seconds(61))
        #expect(!answer8)
    }

    @Test func aChangeRestartsTheLongestSilence() {
        var gate = LogChangeGate<Int>(repeatingAfter: .seconds(60))
        _ = gate.passes(4, at: start)
        _ = gate.passes(5, at: start + .seconds(50))
        let answer9 = gate.passes(5, at: start + .seconds(100))
        #expect(!answer9)
        let answer10 = gate.passes(5, at: start + .seconds(110))
        #expect(answer10)
    }
}
