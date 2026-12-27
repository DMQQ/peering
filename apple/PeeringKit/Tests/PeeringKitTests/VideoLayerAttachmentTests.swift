import Testing

@testable import PeeringKit

@Suite("The display layer a stream's pictures go to")
struct VideoLayerAttachmentTests {
    private typealias Attachment = VideoLayerAttachment<Int>

    @Test("a layer is attached the moment it is mounted")
    func mountedLayerIsAttached() {
        var attachment = Attachment()

        #expect(attachment.mount(1) == .attach(1))
        #expect(attachment.attached == 1)
    }

    @Test("a session ended while its layer stays mounted leaves the layer attached, so the next session's pictures are shown")
    func sessionEndedUnderAMountedLayer() {
        var attachment = Attachment()
        _ = attachment.mount(1)
        attachment.streamConfigured()
        #expect(attachment.frameArrived(at: 0) == .show(on: 1))

        #expect(attachment.streamEnded() == 1)
        #expect(attachment.attached == 1)

        attachment.streamConfigured()
        #expect(attachment.frameArrived(at: 8) == .show(on: 1))
    }

    @Test("a stream that ends with no layer has no picture to clear")
    func streamEndedWithNoLayer() {
        var attachment = Attachment()

        #expect(attachment.streamEnded() == nil)
    }

    @Test("a newer layer takes the pictures from an older one")
    func newerLayerTakesOver() {
        var attachment = Attachment()
        _ = attachment.mount(1)

        #expect(attachment.mount(2) == .attach(2))
        #expect(attachment.frameArrived(at: 0) == .show(on: 2))
    }

    @Test("mounting the layer already being fed changes nothing")
    func mountingTheAttachedLayerAgain() {
        var attachment = Attachment()
        _ = attachment.mount(1)

        #expect(attachment.mount(1) == .unchanged)
    }

    @Test("when the layer being fed goes away, the newest one still mounted is fed")
    func fedLayerGoesAway() {
        var attachment = Attachment()
        _ = attachment.mount(1)
        _ = attachment.mount(2)
        _ = attachment.mount(3)

        #expect(attachment.unmount(3) == .attach(2))
        #expect(attachment.frameArrived(at: 0) == .show(on: 2))
    }

    @Test("an older layer going away leaves the one being fed alone")
    func olderLayerGoesAway() {
        var attachment = Attachment()
        _ = attachment.mount(1)
        _ = attachment.mount(2)

        #expect(attachment.unmount(1) == .unchanged)
        #expect(attachment.unmount(7) == .unchanged)
        #expect(attachment.attached == 2)
    }

    @Test("the last layer going away releases the attachment and pictures are held")
    func lastLayerGoesAway() {
        var attachment = Attachment()
        _ = attachment.mount(1)

        #expect(attachment.unmount(1) == .release)
        #expect(attachment.attached == nil)
        #expect(attachment.frameArrived(at: 0) == .hold)
    }

    @Test("a picture that beats its layer onto the screen is held without a word")
    func pictureBeforeTheLayer() {
        var attachment = Attachment()
        attachment.streamConfigured()

        #expect(attachment.frameArrived(at: 10) == .hold)
        #expect(attachment.frameArrived(at: 10.5) == .hold)
        #expect(attachment.mount(1) == .attach(1))
        #expect(attachment.frameArrived(at: 10.6) == .show(on: 1))
    }

    @Test("pictures still held once a layer should have been there are reported once, with how many")
    func heldPicturesAreReportedOnce() {
        var attachment = Attachment()
        attachment.streamConfigured()
        let start = 100.0

        #expect(attachment.frameArrived(at: start) == .hold)
        #expect(attachment.frameArrived(at: start + 1) == .hold)
        #expect(attachment.frameArrived(at: start + Attachment.graceBeforeReporting) == .holdAndReport(heldSoFar: 3))
        #expect(attachment.frameArrived(at: start + 30) == .hold)
    }

    @Test("each stream description is reported for on its own")
    func reportIsPerStream() {
        var attachment = Attachment()
        attachment.streamConfigured()
        _ = attachment.frameArrived(at: 0)
        _ = attachment.frameArrived(at: 5)

        attachment.streamConfigured()

        #expect(attachment.frameArrived(at: 6) == .hold)
        #expect(attachment.frameArrived(at: 6 + Attachment.graceBeforeReporting) == .holdAndReport(heldSoFar: 2))
    }

    @Test("a gap with no layer is timed from its own first held picture, not from an earlier gap")
    func laterGapIsTimedFresh() {
        var attachment = Attachment()
        attachment.streamConfigured()
        _ = attachment.frameArrived(at: 0)
        _ = attachment.mount(1)
        _ = attachment.frameArrived(at: 1)
        _ = attachment.unmount(1)

        #expect(attachment.frameArrived(at: 50) == .hold)
        #expect(attachment.frameArrived(at: 50 + Attachment.graceBeforeReporting) == .holdAndReport(heldSoFar: 3))
    }

    @Test("a stream that ended starts the next one's count from nothing")
    func endedStreamForgetsItsHeldPictures() {
        var attachment = Attachment()
        attachment.streamConfigured()
        _ = attachment.frameArrived(at: 0)
        _ = attachment.frameArrived(at: 5)

        _ = attachment.streamEnded()
        attachment.streamConfigured()

        #expect(attachment.frameArrived(at: 6) == .hold)
        #expect(attachment.frameArrived(at: 9) == .holdAndReport(heldSoFar: 2))
    }
}
