import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

/// The caret follower as the phone drives it: each caret judged from where the picture is heading, the machine ticked a frame at a time.
struct PictureViewportMachineCaretTests {
    private let frame = 1.0 / 120

    private let scene = PictureViewportMachine.Scene(
        canvas: CGSize(width: 393, height: 852), pixelSize: CGSize(width: 3024, height: 1964),
        baseScale: 1, topInset: 59, coverTop: nil, restingGap: nil, margin: .zero
    )

    /// Caret steps in Mac points from typing recorded in Chrome, a backspace among them, at about seven keys a second.
    private let typedSteps: [CGFloat] = [10, 9, 8, 4, 9, 8, 3, 8, 7, 4, 9, 5, 8, 11, 8, 4, -8, 5, 8, 7, 5, 3, 8, 13, 8, 8, 4, 8, -4, 8, 8, 5, 4, 4, 9, 8, 4, 4, 8, 7]

    @Test func theFollowComesToRestExactlyOnItsTarget() {
        var machine = PictureViewportMachine(scene: scene)
        let target = PictureViewport(zoom: 2.9, pan: CGSize(width: -140, height: 30))
        machine.follow(target)
        var frames = 0
        while machine.tick(by: frame), frames < 1200 { frames += 1 }
        #expect(frames < 1200)
        #expect(machine.drawn == target)
    }

    private func panAcross(typing steps: [CGFloat], firstKeyAfter firstFrames: Int) throws -> [CGFloat] {
        let follow = CaretFollow(
            canvas: scene.canvas, pixelSize: scene.pixelSize, pointSize: CGSize(width: 1512, height: 982),
            baseScale: 1, visible: CGRect(x: 0, y: 59, width: 393, height: 405)
        )
        var machine = PictureViewportMachine(scene: scene)
        var caret = NormalizedPoint(x: 0.1, y: 0.25)
        machine.follow(try #require(follow.viewport(showing: caret, from: machine.drawn)))
        var acrossByFrame: [CGFloat] = []
        func run(frames: Int) {
            for _ in 0 ..< frames {
                machine.tick(by: frame)
                acrossByFrame.append(machine.drawn.pan.width)
            }
        }
        run(frames: firstFrames)
        for step in steps {
            caret = NormalizedPoint(x: caret.x + Double(step) / 1512, y: caret.y)
            if let next = follow.viewport(showing: caret, from: machine.drawn, heading: machine.caretGoal) {
                machine.follow(next)
            }
            run(frames: 18)
        }
        #expect(abs(machine.drawn.zoom - 0.75 * 1512 / 393) < 0.01)
        return acrossByFrame
    }

    @Test func typingAlongALineMovesThePictureOneWayEvenThroughABackspace() throws {
        let across = try panAcross(typing: Array(repeating: typedSteps, count: 3).flatMap { $0 }, firstKeyAfter: 120)
        let moves = zip(across.dropFirst(120), across.dropFirst(121)).map { $1 - $0 }
        #expect(moves.allSatisfy { $0 <= 0 })
        let followingFrom = try #require(moves.firstIndex { $0 < -0.01 })
        #expect(moves[followingFrom...].filter { $0 > -0.01 }.isEmpty)
    }

    @Test func aKeystrokeDuringTheZoomInDoesNotStopItHalfway() throws {
        _ = try panAcross(typing: typedSteps, firstKeyAfter: 12)
    }

    @Test func aWindowThatTurnsTallOnTheMacComesBackToTheMiddle() {
        let wide = PictureViewportMachine.Scene(
            canvas: CGSize(width: 800, height: 400), pixelSize: CGSize(width: 1600, height: 900),
            baseScale: 1, topInset: 0, coverTop: nil, restingGap: nil, margin: .zero
        )
        var tall = wide
        tall.pixelSize = CGSize(width: 900, height: 1600)
        var machine = PictureViewportMachine(scene: wide)
        machine.pinch(by: 2, around: CGPoint(x: 100, y: 200))
        machine.endPinch()
        var frames = 0
        while machine.tick(by: frame), frames < 1200 { frames += 1 }
        #expect(machine.drawn.pan.width > 0)

        machine.update(tall)
        while machine.tick(by: frame), frames < 2400 { frames += 1 }
        #expect(machine.drawn.pan.width == 0)
    }
}
