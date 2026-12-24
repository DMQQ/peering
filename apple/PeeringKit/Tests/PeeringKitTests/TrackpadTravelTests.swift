import CoreGraphics
import Testing
@testable import PeeringKit

@Suite("Trackpad travel")
struct TrackpadTravelTests {
    @Test("a finger moving the same distance sideways and upward moves the pointer the same distance")
    func oneScale() {
        let pad = CGSize(width: 400, height: 200)
        let screen = CGSize(width: 1600, height: 1000)

        let across = TrackpadEngine.travel(padFraction: CGSize(width: 40 / pad.width, height: 0), padSize: pad, screen: screen)
        let up = TrackpadEngine.travel(padFraction: CGSize(width: 0, height: 40 / pad.height), padSize: pad, screen: screen)

        #expect(across.width == up.height)
        #expect(across.width == 160)
    }

    @Test("an unmeasured pad moves nothing")
    func unmeasured() {
        #expect(TrackpadEngine.travel(padFraction: CGSize(width: 1, height: 1), padSize: .zero, screen: CGSize(width: 10, height: 10)) == .zero)
    }
}
