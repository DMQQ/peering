import CoreGraphics
import Testing
@testable import PeeringKit

@Suite("PictureViewportMachine caret and jumps")
struct PictureViewportMachineFollowTests {
    typealias Machine = PictureViewportMachine
    typealias Base = PictureViewportMachineTests

    @Test("following the caret gives the old viewport back when it ends, with the sheet's lift on top")
    func caretFollowRestores() {
        var machine = Base.machine()
        machine.update(Base.scene(cover: 480))
        Base.settle(&machine)
        let saved = machine.user
        machine.follow(PictureViewport(zoom: 2, pan: CGSize(width: 40, height: -90)))
        Base.settle(&machine)
        #expect(machine.drawn == PictureViewport(zoom: 2, pan: CGSize(width: 40, height: -90)))
        #expect(machine.isFollowingCaret)
        machine.endCaretFollow()
        Base.settle(&machine)
        #expect(machine.user == saved)
        #expect(!machine.isFollowingCaret)
        #expect(abs(Base.bottomEdge(machine.drawn, scene: machine.scene) - 472) < 0.01)
    }

    @Test("a picture the user moved is left where it is when the keyboard closes, and not followed again until resumed")
    func releasedCaretStaysPut() {
        var machine = Base.machine()
        machine.follow(PictureViewport(zoom: 2, pan: CGSize(width: 0, height: -90)))
        Base.settle(&machine)
        machine.pan(by: CGSize(width: 15, height: 0))
        #expect(machine.caretIsReleased)
        machine.follow(PictureViewport(zoom: 3, pan: .zero))
        #expect(machine.goal == nil)
        let held = machine.user
        machine.endCaretFollow()
        Base.settle(&machine)
        #expect(machine.user == held)
        machine.follow(PictureViewport(zoom: 2, pan: .zero))
        machine.resumeCaretFollow()
        machine.follow(PictureViewport(zoom: 2, pan: .zero))
        #expect(machine.goal != nil)
    }

    @Test("a new caret target mid-glide keeps the speed already gathered")
    func caretRetargetKeepsVelocity() {
        var machine = Base.machine()
        machine.follow(PictureViewport(zoom: 2, pan: CGSize(width: 0, height: -200)))
        for _ in 0 ..< 10 { machine.tick(by: 1.0 / 60) }
        let before = machine.drawn.pan.height
        machine.follow(PictureViewport(zoom: 2, pan: CGSize(width: 0, height: -260)))
        machine.tick(by: 1.0 / 60)
        let step = machine.drawn.pan.height - before
        #expect(step < 0)
        #expect(abs(step) > 0.2)
    }
}
