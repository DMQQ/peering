import CoreGraphics
import Testing
@testable import PeeringKit

@Suite("PictureViewportMachine")
struct PictureViewportMachineTests {
    typealias Machine = PictureViewportMachine

    /// A 400 by 800 canvas with a 16:9 picture fitted to its width: 225 points tall, its top at 287.5.
    static func scene(cover: CGFloat? = nil, gap: CGFloat? = 8, canvas: CGSize = CGSize(width: 400, height: 800), base: CGFloat = 1) -> Machine.Scene {
        Machine.Scene(
            canvas: canvas, pixelSize: CGSize(width: 1920, height: 1080), baseScale: base,
            topInset: 60, coverTop: cover, restingGap: cover == nil ? nil : gap, margin: .zero
        )
    }

    static func machine(cover: CGFloat? = nil) -> Machine {
        Machine(scene: scene(cover: cover))
    }

    /// Runs the clock at 60 frames a second until nothing moves, and reports the largest step the drawn picture took in one frame.
    @discardableResult
    static func settle(_ machine: inout Machine, frames: Int = 600) -> CGFloat {
        var largest: CGFloat = 0
        var previous = machine.drawn.pan.height
        for _ in 0 ..< frames {
            let moving = machine.tick(by: 1.0 / 60)
            largest = max(largest, abs(machine.drawn.pan.height - previous))
            previous = machine.drawn.pan.height
            if !moving { return largest }
        }
        Issue.record("still moving after \(frames) frames")
        return largest
    }

    static func bottomEdge(_ viewport: PictureViewport, scene: Machine.Scene) -> CGFloat {
        let height = CanvasGeometry.videoRect(bounds: scene.canvas, pixelSize: scene.pixelSize).height * scene.baseScale * viewport.zoom
        return (scene.canvas.height + height) / 2 + viewport.pan.height
    }

    static func topEdge(_ viewport: PictureViewport, scene: Machine.Scene) -> CGFloat {
        bottomEdge(viewport, scene: scene) - scene.drawnHeight(zoom: viewport.zoom)
    }

    @Test("a fitted picture under a sheet rests on it with the gap, and in the middle with none")
    func fittedRestsOnSheet() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        #expect(abs(Self.bottomEdge(machine.drawn, scene: machine.scene) - 472) < 0.01)
        machine.update(Self.scene(cover: nil))
        Self.settle(&machine)
        #expect(machine.drawn.pan == .zero)
    }

    @Test("a second sheet opening finds the same rest, whatever the picture did in between")
    func secondOpenIsTheSameAsTheFirst() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        let first = machine.drawn
        machine.update(Self.scene(cover: nil))
        Self.settle(&machine)
        machine.pan(by: CGSize(width: 12, height: -30))
        machine.jumpToFit(lift: .atOnce)
        machine.update(Self.scene(cover: nil))
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        #expect(machine.drawn == first)
    }

    @Test("a pinch that fits the picture again with a sheet open leaves it above the sheet, not centred")
    func pinchOutKeepsTheSheetClear() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        machine.pinch(by: 1.5, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        Self.settle(&machine)
        machine.pinch(by: 0.5, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        Self.settle(&machine)
        #expect(machine.user.zoom <= 1.01)
        #expect(Self.bottomEdge(machine.drawn, scene: machine.scene) <= 480)
        #expect(machine.drawn.pan.height < 0)
    }

    @Test("a picture pinched in a little keeps its bottom edge off the sheet, and gives the lift back when the sheet goes")
    func zoomedClearsTheSheetAndGivesItBack() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        machine.pinch(by: 1.2, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        Self.settle(&machine)
        #expect(Self.bottomEdge(machine.drawn, scene: machine.scene) <= 480.01)
        let zoom = machine.user.zoom
        machine.update(Self.scene(cover: nil))
        Self.settle(&machine)
        #expect(machine.drawn.zoom == zoom)
        #expect(abs(machine.drawn.pan.height - machine.user.pan.height) < 0.01)
        #expect(machine.lift == 0)
    }

    @Test("dragging a zoomed picture under a sheet moves it by exactly the finger's travel")
    func dragIsOneToOne() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        machine.pinch(by: 3, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        Self.settle(&machine)
        let before = machine.drawn.pan
        machine.pan(by: CGSize(width: -20, height: -35))
        #expect(machine.drawn.pan.width == before.width - 20)
        #expect(machine.drawn.pan.height == before.height - 35)
        Self.settle(&machine)
        #expect(machine.drawn.pan == CGSize(width: before.width - 20, height: before.height - 35))
    }

    @Test("the picture's bottom edge can be brought up to a sheet and no further than the sheet's top")
    func dragCannotHideTheBottomUnderTheSheet() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        machine.pinch(by: 3, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        for _ in 0 ..< 20 { machine.pan(by: CGSize(width: 0, height: -500)) }
        Self.settle(&machine)
        #expect(Self.bottomEdge(machine.drawn, scene: machine.scene) <= 480.01)
    }

    @Test("a sheet that changes while a reset runs bends the move: no frame jumps")
    func coverChangeJoinsAReset() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        machine.pinch(by: 2, around: CGPoint(x: 100, y: 300))
        machine.endPinch()
        Self.settle(&machine)
        machine.reset()
        for _ in 0 ..< 6 { machine.tick(by: 1.0 / 60) }
        machine.update(Self.scene(cover: 420))
        let largest = Self.settle(&machine)
        #expect(largest < 25)
        #expect(machine.user == PictureViewport(zoom: 1, pan: .zero))
        #expect(abs(Self.bottomEdge(machine.drawn, scene: machine.scene) - 412) < 0.01)
    }

    @Test("switching from one sheet to a taller one glides without a drop to the middle")
    func sheetToSheetNeverPassesThroughTheMiddle() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        machine.update(Self.scene(cover: 300))
        let start = machine.drawn.pan.height
        var lowest = start
        for _ in 0 ..< 120 {
            machine.tick(by: 1.0 / 60)
            lowest = max(lowest, machine.drawn.pan.height)
        }
        // Never lower than where it started: the picture only rises further.
        #expect(lowest <= start + 0.01)
        #expect(machine.drawn.pan.height < -40)
    }

    @Test("the spot under the fingers stays there while a sheet is open, as the pinch runs and after it lets go")
    func pinchUnderASheetStaysUnderTheFingers() {
        var machine = Self.machine(cover: 480)
        Self.settle(&machine)
        let middle = machine.scene.canvas.height / 2
        let anchor = CGPoint(x: 200, y: middle + machine.drawn.pan.height - 15)
        let held = (anchor.y - middle - machine.drawn.pan.height) / machine.drawn.zoom
        func drawnSpot() -> CGFloat { middle + held * machine.drawn.zoom + machine.drawn.pan.height }

        for _ in 0 ..< 30 {
            machine.pinch(by: 1.04, around: anchor)
            machine.tick(by: 1.0 / 60)
            #expect(abs(drawnSpot() - anchor.y) < 0.5)
        }
        machine.endPinch()
        Self.settle(&machine)
        #expect(abs(drawnSpot() - anchor.y) < 0.5)
    }

    @Test("a pinch ends while the sheet is still sliding up and the picture still arrives above it")
    func pinchEndsMidSlide() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 700))
        for _ in 0 ..< 4 { machine.tick(by: 1.0 / 60) }
        machine.pinch(by: 0.9, around: CGPoint(x: 200, y: 400))
        machine.update(Self.scene(cover: 480))
        machine.endPinch()
        Self.settle(&machine)
        #expect(Self.bottomEdge(machine.drawn, scene: machine.scene) <= 480.01)
    }

    @Test("a new pinch takes a running reset from it")
    func pinchCancelsAGoal() {
        var machine = Self.machine()
        machine.pinch(by: 2, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        machine.reset()
        machine.tick(by: 1.0 / 60)
        let zoom = machine.user.zoom
        machine.pinch(by: 1.1, around: CGPoint(x: 200, y: 400))
        machine.tick(by: 0.5)
        #expect(abs(machine.user.zoom - zoom * 1.1) < 0.001)
    }

    @Test("a pinch does not clamp the pan under the fingers, and the end of it brings the picture inside its range")
    func pinchClampsOnlyAtTheEnd() {
        var machine = Self.machine()
        machine.pinch(by: 2, around: CGPoint(x: 380, y: 100))
        machine.pan(by: CGSize(width: -900, height: 0))
        let limit0 = machine.scene.panLimit(zoom: machine.user.zoom)
        #expect(abs(machine.user.pan.width) > limit0.width)
        machine.endPinch()
        Self.settle(&machine)
        let limit = machine.scene.panLimit(zoom: machine.user.zoom)
        #expect(abs(machine.user.pan.width) <= limit.width + 0.01)
    }

    @Test("a picture pinched smaller than the screen may rest only a little off the middle")
    func aSmallPictureStaysNearTheMiddle() {
        var machine = Self.machine()
        for step in [2, 0.4] {
            machine.pinch(by: step, around: CGPoint(x: 380, y: 300))
            machine.endPinch()
        }
        Self.settle(&machine)
        #expect(abs(machine.user.zoom - 0.8) < 0.001)
        // The fingers left it 36 to the side; at 0.8 it is allowed 32. The 20 it is off vertically is inside that.
        #expect(abs(machine.user.pan.width - 32) < 0.1 && abs(machine.user.pan.height + 20) < 0.1)
    }

    @Test("a turn of the phone brings a pan from the other orientation inside the new range")
    func rotationClamps() {
        var machine = Self.machine()
        machine.pinch(by: 3, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        machine.pan(by: CGSize(width: 300, height: 0))
        machine.update(Self.scene(canvas: CGSize(width: 800, height: 400)))
        Self.settle(&machine)
        let limit = machine.scene.panLimit(zoom: machine.user.zoom)
        #expect(abs(machine.user.pan.width) <= limit.width + 0.01)
    }

    @Test("a hard reset to the fit can arrive already lifted, or uncovered and then rise")
    func jumpToFitModes() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 480))
        Self.settle(&machine)
        machine.pinch(by: 2, around: CGPoint(x: 200, y: 400))
        machine.endPinch()
        machine.jumpToFit(lift: .atOnce)
        #expect(machine.drawn == machine.fittedRest)
        #expect(!machine.isMoving)
        machine.jumpToFit(lift: .none)
        #expect(machine.drawn.pan == .zero)
        #expect(machine.isMoving)
        Self.settle(&machine)
        #expect(machine.drawn == machine.fittedRest)
    }

    @Test("the keyboard bar centres a fitted picture in the room above it")
    func keyboardCentres() {
        var machine = Self.machine()
        machine.update(Self.scene(cover: 500, gap: nil))
        var scene = Self.scene(cover: 500)
        scene.restingGap = nil
        machine.update(scene)
        Self.settle(&machine)
        let top = (800 - 225) / 2 + machine.drawn.pan.height
        #expect(abs(top - (60 + (500 - 60 - 225) / 2)) < 0.01)
    }

    @Test("nothing moves when nothing changed")
    func quietWhenIdle() {
        var machine = Self.machine()
        #expect(!machine.isMoving)
        let moving = machine.tick(by: 1.0 / 60)
        #expect(!moving)
        machine.update(Self.scene(cover: 480))
        #expect(machine.isMoving)
        Self.settle(&machine)
        #expect(!machine.isMoving)
    }

    @Test("a picture zoomed over a sheet stays where it is when the sheet closes")
    func zoomedUnderSheetDoesNotDrop() {
        var machine = Self.machine(cover: 480)
        Self.settle(&machine)
        machine.pinch(by: 2, around: CGPoint(x: 200, y: 250))
        machine.endPinch()
        Self.settle(&machine)
        let seen = machine.drawn
        machine.update(Self.scene(cover: nil))
        Self.settle(&machine)
        #expect(abs(machine.drawn.pan.height - seen.pan.height) < 0.5)
        #expect(machine.drawn.zoom == seen.zoom)
    }
}
