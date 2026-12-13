import Testing

@testable import PeeringKit

@Suite("Picture arrival")
struct PictureArrivalTests {
    @Test("a reconnect in the same run waits for its own first frame, not an earlier session's")
    func earlierSessionsDoNotCount() {
        #expect(!PictureArrival.hasArrived(framesNow: 3, framesAtStart: 3))
    }

    @Test("the first frame after the connection began counts")
    func ownFrameCounts() {
        #expect(PictureArrival.hasArrived(framesNow: 4, framesAtStart: 3))
    }

    @Test("the first session of a launch waits until a frame arrives")
    func coldLaunch() {
        #expect(!PictureArrival.hasArrived(framesNow: 0, framesAtStart: 0))
        #expect(PictureArrival.hasArrived(framesNow: 1, framesAtStart: 0))
    }

    @Test("with no start noted it keeps waiting rather than ending early")
    func unknownStartWaits() {
        #expect(!PictureArrival.hasArrived(framesNow: 7, framesAtStart: nil))
    }
}
