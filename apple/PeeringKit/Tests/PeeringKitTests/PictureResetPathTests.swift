import CoreGraphics
import Testing
@testable import PeeringKit

/// The way back to the fit is one move: the picture never rises past where it is going to come down again.
struct PictureResetPathTests {
    private static let canvas = CGSize(width: 393, height: 852)

    private static func scene(coverTop: CGFloat?, gap: CGFloat?) -> PictureViewportMachine.Scene {
        PictureViewportMachine.Scene(
            canvas: canvas, pixelSize: CGSize(width: 2880, height: 1800), baseScale: 1, topInset: 59, roomTop: 120,
            coverTop: coverTop, restingGap: gap, margin: .zero
        )
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let coverTop: CGFloat?
        let gap: CGFloat?
        let zoom: CGFloat
        let pan: CGSize
        var testDescription: String { "\(name) \(zoom)x panned \(pan.height)" }
    }

    private static let cases: [Case] = [("nothing open", nil, nil), ("the trackpad open", 480, 8), ("the keyboard bar up", 460, nil)].flatMap { cover in
        [2, 4, 6].flatMap { zoom in
            [-200, 0, 200].map { Case(name: cover.0, coverTop: cover.1, gap: cover.2, zoom: zoom, pan: CGSize(width: 60, height: $0)) }
        }
    }

    @Test(arguments: cases)
    func thePictureGoesStraightToItsRest(_ example: Case) {
        var machine = PictureViewportMachine(scene: Self.scene(coverTop: example.coverTop, gap: example.gap))
        machine.pinch(by: example.zoom, around: CGPoint(x: Self.canvas.width / 2, y: Self.canvas.height / 2))
        machine.endPinch()
        machine.pan(by: example.pan)
        for _ in 0..<240 { machine.tick(by: 1.0 / 120) }

        let start = machine.drawn.pan.height
        let rest = machine.fittedRest.pan.height
        machine.reset()
        #expect(abs(machine.drawn.pan.height - start) < 0.01, "It jumped as the button was pressed")
        var path = [start]
        for _ in 0..<240 {
            machine.tick(by: 1.0 / 120)
            path.append(machine.drawn.pan.height)
        }
        #expect(machine.drawn == machine.fittedRest)
        let (low, high) = (min(start, rest) - 1, max(start, rest) + 1)
        #expect(path.allSatisfy { $0 >= low && $0 <= high }, "It left the way from \(start) to \(rest): \(path.min() ?? 0) to \(path.max() ?? 0)")
    }
}
