import Testing

@testable import PeeringKit

struct SpringChaseTests {
    private let frame = 1.0 / 120

    @Test func reachesItsTargetWithoutOvershooting() {
        var chase = SpringChase(value: 0)
        var highest = 0.0
        for _ in 0..<240 {
            chase.step(toward: 100, by: frame, response: 0.4)
            highest = max(highest, chase.value)
        }
        #expect(highest <= 100.000_001)
        #expect(chase.hasSettled(at: 100, within: 0.5))
    }

    @Test func keepsItsSpeedWhenTheTargetMovesOn() {
        var chase = SpringChase(value: 0)
        for _ in 0..<12 { chase.step(toward: 100, by: frame, response: 0.4) }
        let before = chase.velocity
        chase.step(toward: 120, by: frame, response: 0.4)
        #expect(before > 0)
        #expect(chase.velocity >= before)
    }

    @Test func aLongFrameLandsInsteadOfOvershooting() {
        var chase = SpringChase(value: 0)
        chase.step(toward: 50, by: 5, response: 0.4)
        #expect(chase.hasSettled(at: 50, within: 0.01))
    }

    @Test func aMovingChaseHasNotSettled() {
        var chase = SpringChase(value: 0)
        chase.step(toward: 100, by: frame, response: 0.4)
        #expect(!chase.hasSettled(at: 100, within: 0.5))
    }
}
