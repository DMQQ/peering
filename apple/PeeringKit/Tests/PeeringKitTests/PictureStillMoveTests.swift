import CoreGraphics
import Testing
@testable import PeeringKit

@Suite("The frozen picture during a switch")
struct PictureStillMoveTests {
    private typealias Machine = PictureViewportMachine

    private let from = PictureViewport(zoom: 1, pan: .zero)
    private let to = PictureViewport(zoom: 3, pan: CGSize(width: -120, height: 40))

    private func machine() -> Machine { PictureViewportMachineTests.machine() }

    @Test("it starts where it was and ends exactly on the target, then the clock can stop")
    func travels() {
        var machine = machine()
        machine.moveStill(from: from, to: to)
        #expect(machine.still?.viewport == from)
        #expect(machine.isMoving)

        PictureViewportMachineTests.settle(&machine)

        #expect(machine.still?.viewport == to)
        #expect(machine.still?.hasArrived == true)
        #expect(!machine.isMoving)
    }

    @Test("a move to where it already is has arrived at once")
    func nowhereToGo() {
        var machine = machine()
        machine.moveStill(from: to, to: to)
        #expect(machine.still?.hasArrived == true)
        #expect(!machine.isMoving)
    }

    @Test("moving the live picture leaves the frozen one on its own path")
    func liveIsSeparate() {
        var steered = machine()
        var left = machine()
        steered.moveStill(from: from, to: to)
        left.moveStill(from: from, to: to)

        steered.jumpToFit(lift: .none)
        steered.pan(by: CGSize(width: 30, height: 30))
        for _ in 0 ..< 6 {
            steered.tick(by: 1.0 / 60)
            left.tick(by: 1.0 / 60)
        }

        #expect(steered.still?.viewport == left.still?.viewport)
    }

    @Test("held elsewhere it stays put, and dropped it is gone")
    func holdAndDrop() {
        var machine = machine()
        machine.moveStill(from: from, to: to)
        machine.holdStill(at: from)
        machine.tick(by: 1)
        #expect(machine.still?.viewport == from)

        machine.dropStill()
        #expect(machine.still == nil)
        #expect(!machine.isMoving)
    }

    @Test("the spring covers no ground at the start and nearly all of it by the end")
    func curve() {
        #expect(PictureStill.progress(at: 0) == 0)
        #expect(abs(PictureStill.progress(at: PictureStill.duration) - 1) < 0.02)
    }
}
