import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

struct CaretGlideTests {
    private let frame = 1.0 / 120

    @Test func theGlideComesToRestExactlyOnItsTarget() {
        let target = PictureViewport(zoom: 2.9, pan: CGSize(width: -140, height: 30))
        var glide = CaretGlide(from: PictureViewport(zoom: 1, pan: .zero))
        var last = glide.step(toward: target, by: frame)
        for _ in 0..<600 where !last.isSettled { last = glide.step(toward: target, by: frame) }
        #expect(last.isSettled)
        #expect(last.viewport == target)
    }

    /// Caret steps in Mac points from typing recorded in Chrome, a backspace among them, at about seven keys a second.
    private let typedSteps: [CGFloat] = [10, 9, 8, 4, 9, 8, 3, 8, 7, 4, 9, 5, 8, 11, 8, 4, -8, 5, 8, 7, 5, 3, 8, 13, 8, 8, 4, 8, -4, 8, 8, 5, 4, 4, 9, 8, 4, 4, 8, 7]

    /// Drives the glide the way the follower on the phone does, each caret judged from where the glide is heading, and returns the pan across at every frame.
    private func glideAcross(typing steps: [CGFloat], firstKeyAfter firstFrames: Int) throws -> [CGFloat] {
        let follow = CaretFollow(
            canvas: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            pointSize: CGSize(width: 1512, height: 982),
            baseScale: 1,
            visible: CGRect(x: 0, y: 59, width: 393, height: 405)
        )
        var caret = NormalizedPoint(x: 0.1, y: 0.25)
        var picture = PictureViewport(zoom: 1, pan: .zero)
        var target = try #require(follow.viewport(showing: caret, from: picture))
        var glide: CaretGlide? = CaretGlide(from: picture)
        var acrossByFrame: [CGFloat] = []
        func run(frames: Int) {
            for _ in 0..<frames {
                if var running = glide {
                    let step = running.step(toward: target, by: frame)
                    picture = step.viewport
                    glide = step.isSettled ? nil : running
                }
                acrossByFrame.append(picture.pan.width)
            }
        }
        run(frames: firstFrames)
        for step in steps {
            caret = NormalizedPoint(x: caret.x + Double(step) / 1512, y: caret.y)
            if let next = follow.viewport(showing: caret, from: picture, heading: target) {
                target = next
                glide = glide ?? CaretGlide(from: picture)
            }
            run(frames: 18)
        }
        #expect(abs(picture.zoom - 0.75 * 1512 / 393) < 0.01)
        return acrossByFrame
    }

    @Test func typingAlongALineGlidesThePictureOneWayEvenThroughABackspace() throws {
        let across = try glideAcross(typing: Array(repeating: typedSteps, count: 3).flatMap { $0 }, firstKeyAfter: 120)
        let moves = zip(across.dropFirst(120), across.dropFirst(121)).map { $1 - $0 }
        #expect(moves.allSatisfy { $0 <= 0 })
        // Once following, it keeps moving until the typing ends rather than stepping along a keystroke at a time.
        let followingFrom = try #require(moves.firstIndex { $0 < -0.01 })
        #expect(moves[followingFrom...].filter { $0 > -0.01 }.count == 0)
    }

    @Test func aKeystrokeDuringTheZoomInDoesNotStopItHalfway() throws {
        _ = try glideAcross(typing: typedSteps, firstKeyAfter: 12)
    }
}
