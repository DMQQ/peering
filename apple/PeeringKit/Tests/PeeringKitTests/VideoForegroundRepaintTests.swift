import Testing

@testable import PeeringKit

@Suite("The display layer after the background")
struct VideoForegroundRepaintTests {
    private func action(failed: Bool, last: Bool = true, keyframe: Bool = true, live: Bool = true) -> VideoForegroundRepaint.Action {
        VideoForegroundRepaint.action(rendererFailed: failed, hasLastFrame: last, hasKeyframe: keyframe, streamIsLive: live)
    }

    @Test("a decoder that survived is handed its last picture again")
    func repeatsTheLastFrame() {
        #expect(action(failed: false) == .repeatLastFrame)
        #expect(action(failed: false, keyframe: false) == .repeatLastFrame)
    }

    @Test("a decoder that survived with no picture yet is left alone")
    func nothingToRepeat() {
        #expect(action(failed: false, last: false) == .nothing)
    }

    @Test("a layer that failed while away is started again from the last keyframe")
    func restartsAFailedLayer() {
        #expect(action(failed: true) == .restartFromKeyframe)
    }

    @Test("a failed layer is never handed a delta: without a keyframe it waits")
    func failedWithoutAKeyframe() {
        #expect(action(failed: true, keyframe: false) == .nothing)
    }

    @Test("a failed layer whose stream was reconfigured while away is left to that stream's own keyframe")
    func failedAndReconfigured() {
        #expect(action(failed: true, live: false) == .nothing)
    }
}
