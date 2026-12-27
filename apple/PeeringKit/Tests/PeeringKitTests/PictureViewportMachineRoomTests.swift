import CoreGraphics
import RemoteCore
import Testing
@testable import PeeringKit

/// Where a zoomed picture may be dragged: the room between the chrome along the top and whatever covers the bottom.
@Suite("PictureViewportMachine room")
struct PictureViewportMachineRoomTests {
    typealias Machine = PictureViewportMachine
    typealias Base = PictureViewportMachineTests

    static let roomTop: CGFloat = 105
    static let sheetTop: CGFloat = 470
    static let roomMiddle = (roomTop + sheetTop) / 2

    /// An iPhone held upright showing a 16:10 Mac: fitted to the width the picture is 245.6 tall, and the trackpad sheet leaves a room of 365.
    static func phone(cover: CGFloat? = sheetTop, base: CGFloat = 1) -> Machine.Scene {
        Machine.Scene(
            canvas: CGSize(width: 393, height: 852), pixelSize: CGSize(width: 2560, height: 1600), baseScale: base,
            topInset: 59, roomTop: roomTop, coverTop: cover, restingGap: cover == nil ? nil : 8, margin: .zero
        )
    }

    enum Uncovered: CaseIterable, Sendable {
        case portraitFitted, portraitFilled, landscape

        var scene: Machine.Scene {
            switch self {
            case .portraitFitted: phone(cover: nil)
            case .portraitFilled: phone(cover: nil, base: 852 / 245.625)
            case .landscape:
                Machine.Scene(
                    canvas: CGSize(width: 852, height: 393), pixelSize: CGSize(width: 2560, height: 1600), baseScale: 1,
                    topInset: 0, roomTop: 24, coverTop: nil, restingGap: nil, margin: CGSize(width: 75, height: 32)
                )
            }
        }
    }

    /// The picture pinched to `zoom` about its own middle from its rest, and left until nothing moves.
    static func zoomed(_ zoom: CGFloat, in scene: Machine.Scene) -> Machine {
        var machine = Machine(scene: scene)
        machine.jumpToFit(lift: .atOnce)
        machine.pinch(by: zoom, around: CGPoint(x: scene.canvas.width / 2, y: scene.canvas.height / 2 + machine.drawn.pan.height))
        machine.endPinch()
        Base.settle(&machine)
        return machine
    }

    static func top(_ machine: Machine) -> CGFloat { Base.topEdge(machine.drawn, scene: machine.scene) }
    static func bottom(_ machine: Machine) -> CGFloat { Base.bottomEdge(machine.drawn, scene: machine.scene) }

    /// Far more travel than any range allows, then the clock run out.
    static func dragToTheEnd(_ machine: inout Machine, down: Bool) {
        for _ in 0 ..< 20 { machine.pan(by: CGSize(width: 0, height: down ? 500 : -500)) }
        Base.settle(&machine)
    }

    @Test("under a sheet a drag moves the picture by the finger's travel, and it is still there when the clock has run out", arguments: [30, -30, 120, -150] as [CGFloat])
    func dragUnderASheetStays(travel: CGFloat) {
        var machine = Self.zoomed(2, in: Self.phone())
        let before = Self.top(machine)
        machine.pan(by: CGSize(width: 0, height: travel))
        #expect(abs(Self.top(machine) - (before + travel)) < 0.01)
        Base.settle(&machine)
        #expect(abs(Self.top(machine) - (before + travel)) < 0.01)
    }

    @Test("wherever a drag ends, under a cover of any height or none, nothing is left for the clock to move", arguments: [nil, 300, 470, 700] as [CGFloat?], [1.2, 1.45, 2, 4] as [CGFloat])
    func noDragLeavesAnythingToTheClock(cover: CGFloat?, zoom: CGFloat) {
        var machine = Self.zoomed(zoom, in: Self.phone(cover: cover))
        for travel in stride(from: CGFloat(-390), through: 390, by: 60) {
            machine.pan(by: CGSize(width: 0, height: travel))
            let left = machine.drawn.pan.height
            Base.settle(&machine)
            #expect(abs(machine.drawn.pan.height - left) < 0.01)
        }
    }

    @Test("a picture taller than the room can be dragged down until its top edge is clear of the top chrome, and rests there", arguments: [1.6, 2, 4] as [CGFloat])
    func topEdgeComesIntoTheRoom(zoom: CGFloat) {
        var machine = Self.zoomed(zoom, in: Self.phone())
        Self.dragToTheEnd(&machine, down: true)
        let lowest = Self.top(machine)
        #expect(lowest >= Self.roomTop - 0.01)
        #expect(lowest <= Self.roomMiddle + 0.01)
        machine.pan(by: CGSize(width: 0, height: Self.roomTop - lowest))
        Base.settle(&machine)
        #expect(abs(Self.top(machine) - Self.roomTop) < 0.01)
    }

    @Test("a picture taller than the room can be dragged up until its bottom edge is on the sheet, and rests there", arguments: [1.6, 2, 4] as [CGFloat])
    func bottomEdgeComesUpToTheSheet(zoom: CGFloat) {
        var machine = Self.zoomed(zoom, in: Self.phone())
        Self.dragToTheEnd(&machine, down: false)
        let highest = Self.bottom(machine)
        #expect(highest <= Self.sheetTop + 0.01)
        #expect(highest >= Self.roomMiddle - 0.01)
        machine.pan(by: CGSize(width: 0, height: Self.sheetTop - highest))
        Base.settle(&machine)
        #expect(abs(Self.bottom(machine) - Self.sheetTop) < 0.01)
    }

    @Test("a zoomed picture that fits in the room cannot be dragged out of it, under the top chrome or under the sheet")
    func shortPictureStaysInTheRoom() {
        // 356 tall in a room of 365.
        var machine = Self.zoomed(1.45, in: Self.phone())
        Self.dragToTheEnd(&machine, down: false)
        #expect(Self.top(machine) >= Self.roomTop - 0.01)
        Self.dragToTheEnd(&machine, down: true)
        #expect(Self.bottom(machine) <= Self.sheetTop + 0.01)
        #expect(Self.top(machine) >= Self.roomTop - 0.01)
    }

    @Test("a zoomed picture that fits in the room rests with its bottom edge on the sheet when the pinch left it lower")
    func shortPictureRestsOnTheSheet() {
        var machine = Machine(scene: Self.phone())
        machine.jumpToFit(lift: .atOnce)
        machine.pinch(by: 1.3, around: CGPoint(x: 196.5, y: Self.top(machine)))
        machine.endPinch()
        Base.settle(&machine)
        #expect(abs(Self.bottom(machine) - Self.sheetTop) < 0.01)
        #expect(Self.top(machine) >= Self.roomTop)
    }

    @Test("a pinch that leaves the bottom edge a little under the sheet's top is left where the fingers put it")
    func pinchEndingJustUnderTheSheetStays() {
        var machine = Machine(scene: Self.phone())
        machine.jumpToFit(lift: .atOnce)
        let wanted = Self.sheetTop + 5
        // Doubling about this point takes the bottom edge from its rest to `wanted`.
        machine.pinch(by: 2, around: CGPoint(x: 196.5, y: 2 * Self.bottom(machine) - wanted))
        machine.endPinch()
        #expect(abs(Self.bottom(machine) - wanted) < 0.01)
        Base.settle(&machine)
        #expect(abs(Self.bottom(machine) - wanted) < 0.01)
    }

    @Test("with nothing covering the bottom the top edge still comes out from under the top chrome", arguments: Uncovered.allCases, [1.2, 2, 4] as [CGFloat])
    func topEdgeClearsTheChromeUncovered(layout: Uncovered, zoom: CGFloat) {
        var machine = Self.zoomed(zoom, in: layout.scene)
        Self.dragToTheEnd(&machine, down: true)
        #expect(Self.top(machine) >= machine.scene.roomTop - 0.01)
    }

    @Test("a window nearly as tall as the screen, zoomed a little, still comes out from under the top chrome")
    func tallWindowClearsTheChrome() {
        var scene = Self.phone(cover: nil)
        scene.pixelSize = CGSize(width: 900, height: 1900)
        var machine = Self.zoomed(1.05, in: scene)
        Self.dragToTheEnd(&machine, down: true)
        #expect(Self.top(machine) >= Self.roomTop - 0.01)
    }

    @Test("following the pointer to the top of the Mac's screen under a sheet moves the picture by the travel asked, until the top edge shows")
    func pointerFollowReachesTheTop() {
        var machine = Self.zoomed(2, in: Self.phone())
        let scene = machine.scene
        let follow = PointerFollow(
            canvas: scene.canvas, pixelSize: scene.pixelSize, baseScale: scene.baseScale,
            visible: CGRect(x: 0, y: Self.roomTop, width: scene.canvas.width, height: Self.sheetTop - Self.roomTop)
        )
        for _ in 0 ..< 5 {
            let travel = follow.travel(showing: NormalizedPoint(x: 0.5, y: 0), at: machine.drawn)
            guard travel != .zero else { break }
            let before = Self.top(machine)
            machine.pan(by: travel)
            Base.settle(&machine)
            #expect(abs(Self.top(machine) - (before + travel.height)) < 0.01)
        }
        #expect(abs(Self.top(machine) - Self.roomTop) < 0.01)
    }

    @Test("closing the sheet leaves a picture dragged down to show its top edge where it is")
    func closingTheSheetKeepsADraggedPicture() {
        var machine = Self.zoomed(2, in: Self.phone())
        machine.pan(by: CGSize(width: 0, height: Self.roomTop - Self.top(machine)))
        Base.settle(&machine)
        machine.update(Self.phone(cover: nil))
        Base.settle(&machine)
        #expect(abs(Self.top(machine) - Self.roomTop) < 0.01)
    }

    @Test("a taller sheet replacing this one carries a dragged picture up with it, with no jump")
    func tallerSheetCarriesADraggedPicture() {
        var machine = Self.zoomed(2, in: Self.phone())
        machine.pan(by: CGSize(width: 0, height: Self.roomTop - Self.top(machine)))
        Base.settle(&machine)
        machine.update(Self.phone(cover: 300))
        let largest = Base.settle(&machine)
        #expect(largest < 25)
        #expect(abs(Self.top(machine) - (Self.roomTop - 170)) < 0.01)
    }

    @Test("a sheet that opens over a picture left partly under the top chrome does not make the next drag snap it into the room")
    func firstDragUnderASheetDoesNotSnap() {
        var machine = Self.zoomed(1.45, in: Self.phone(cover: nil))
        Self.dragToTheEnd(&machine, down: false)
        machine.update(Self.phone())
        Base.settle(&machine)
        let before = Self.top(machine)
        #expect(before < Self.roomTop)
        machine.pan(by: CGSize(width: 0, height: 3))
        Base.settle(&machine)
        #expect(abs(Self.top(machine) - (before + 3)) < 0.01)
    }
}
