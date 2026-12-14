import Testing

@testable import PeeringKit

struct HostLimiterAndDurationTests {
    @Test func theDefaultBudgetLetsTwelveEventsThroughAWindow() {
        var limiter = HostDiagnosticLimiter<String>()
        let start = ContinuousClock.now
        var sent = 0
        for _ in 0..<20 where limiter.admit("loop", at: start) != nil { sent += 1 }
        #expect(sent == HostDiagnosticLimiter<String>.defaultPerWindow)
        #expect(HostDiagnosticLimiter<String>.defaultPerWindow == 12)
    }

    @Test func aBudgetOfZeroStillLetsOneThrough() {
        var limiter = HostDiagnosticLimiter<String>(perWindow: 0)
        let start = ContinuousClock.now
        #expect(limiter.admit("a", at: start) != nil)
        #expect(limiter.admit("a", at: start) == nil)
    }

    @Test func aDurationReportsWholeMilliseconds() {
        #expect(Duration.milliseconds(1_250).wholeMilliseconds == 1_250)
        #expect(Duration.seconds(3).wholeMilliseconds == 3_000)
        #expect(Duration.zero.wholeMilliseconds == 0)
    }

    @Test func aSubMillisecondDurationTruncatesToZero() {
        #expect(Duration.microseconds(900).wholeMilliseconds == 0)
    }
}
