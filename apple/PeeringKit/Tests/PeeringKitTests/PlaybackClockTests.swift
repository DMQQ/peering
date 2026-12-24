import Foundation
import Testing
@testable import PeeringKit

@Suite("PlaybackClock")
struct PlaybackClockTests {
    private let zero = Date(timeIntervalSinceReferenceDate: 0)

    @Test("advances between reports, so a bar moves every frame")
    func advancesBetweenReports() {
        var clock = PlaybackClock()
        clock.report(0.2, length: 10, at: zero)
        #expect(abs(clock.fraction(at: zero + 1) - 0.3) < 0.001)
    }

    @Test("a late report does not pull the bar backwards")
    func ignoresSmallDrift() {
        var clock = PlaybackClock()
        clock.report(0, length: 10, at: zero)
        clock.report(0.09, length: 10, at: zero + 1)
        #expect(abs(clock.fraction(at: zero + 1) - 0.1) < 0.001)
    }

    @Test("takes the player's word after a stall or a seek")
    func resyncsAfterLargeDrift() {
        var clock = PlaybackClock()
        clock.report(0, length: 10, at: zero)
        clock.report(0.2, length: 10, at: zero + 5)
        #expect(abs(clock.fraction(at: zero + 5) - 0.2) < 0.001)
    }

    @Test("is empty before a report and after a reset, and never passes the end")
    func staysInRange() {
        var clock = PlaybackClock()
        #expect(clock.fraction(at: zero) == 0)
        clock.report(0.9, length: 10, at: zero)
        #expect(clock.fraction(at: zero + 60) == 1)
        clock.reset()
        #expect(clock.fraction(at: zero + 60) == 0)
    }
}
