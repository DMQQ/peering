import Testing

@testable import PeeringKit

@Suite("The figures the session pill shows on request")
struct SessionStatsReadoutTests {
    @Test("nothing asked for shows nothing")
    func offByDefault() {
        #expect(SessionStatsReadout.line(showsPing: false, showsVideo: false, latencyMilliseconds: 40, framesPerSecond: 30, kilobitsPerSecond: 2000) == nil)
    }

    @Test("ping alone, rounded, and nothing before it is measured")
    func pingOnly() {
        #expect(SessionStatsReadout.line(showsPing: true, showsVideo: false, latencyMilliseconds: 41.6, framesPerSecond: 0, kilobitsPerSecond: 0) == "42 ms")
        #expect(SessionStatsReadout.line(showsPing: true, showsVideo: false, latencyMilliseconds: nil, framesPerSecond: 0, kilobitsPerSecond: 0) == nil)
    }

    @Test("video figures: frames a second and bitrate, kilobits below a megabit")
    func videoOnly() {
        #expect(SessionStatsReadout.line(showsPing: false, showsVideo: true, latencyMilliseconds: nil, framesPerSecond: 29.7, kilobitsPerSecond: 640) == "30 fps · 640 kbps")
        #expect(SessionStatsReadout.line(showsPing: false, showsVideo: true, latencyMilliseconds: nil, framesPerSecond: 60, kilobitsPerSecond: 2_460) == "60 fps · 2.5 Mbps")
    }

    @Test("all of it, ping first")
    func everything() {
        #expect(SessionStatsReadout.line(showsPing: true, showsVideo: true, latencyMilliseconds: 63, framesPerSecond: 30, kilobitsPerSecond: 1_200) == "63 ms · 30 fps · 1.2 Mbps")
    }
}
