import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Keeping the displays' arrangement when one changes size")
struct DisplayArrangementTests {
    private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test("a display on the right follows the right edge in when the laptop gets smaller")
    func aNeighbourOnTheRightFollowsTheEdge() {
        let right = (id: UInt32(2), frame: CGRect(x: 1512, y: -100, width: 1920, height: 1080))
        let origins = DisplayArrangement.origins(of: [right], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(origins[2] == CGPoint(x: 960, y: -100))
    }

    @Test("a display on the left or above stays where it is, because the edge it touches does not move")
    func aNeighbourOnTheLeftOrAboveStays() {
        let left = (id: UInt32(3), frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080))
        let above = (id: UInt32(4), frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080))
        let origins = DisplayArrangement.origins(of: [left, above], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(origins[3] == left.frame.origin)
        #expect(origins[4] == above.frame.origin)
    }

    @Test("a display below follows the bottom edge, and going back out undoes it")
    func aNeighbourBelowFollowsTheBottomEdgeAndComesBack() {
        let below = (id: UInt32(5), frame: CGRect(x: 0, y: 982, width: 1512, height: 900))
        let smaller = DisplayArrangement.origins(of: [below], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(smaller[5] == CGPoint(x: 0, y: 600))

        let shrunk = CGRect(x: 0, y: 0, width: 960, height: 600)
        let moved = (id: UInt32(5), frame: CGRect(origin: smaller[5] ?? .zero, size: below.frame.size))
        let restored = DisplayArrangement.origins(of: [moved], afterResizing: shrunk, to: laptop.size)
        #expect(restored[5] == below.frame.origin)
    }

    @Test("a display beyond the neighbour moves with it, so a chain keeps its gaps")
    func aChainMovesTogether() {
        let near = (id: UInt32(2), frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080))
        let far = (id: UInt32(3), frame: CGRect(x: 3432, y: 0, width: 1920, height: 1080))
        let origins = DisplayArrangement.origins(of: [near, far], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(origins[2]?.x == 960)
        #expect(origins[3]?.x == 2880)
    }

    @Test("a display diagonally past both edges follows both")
    func aDiagonalNeighbourFollowsBothEdges() {
        let corner = (id: UInt32(6), frame: CGRect(x: 1512, y: 982, width: 1000, height: 800))
        let origins = DisplayArrangement.origins(of: [corner], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(origins[6] == CGPoint(x: 960, y: 600))
    }

    @Test("a larger mode pushes the neighbour out by the growth, so nothing overlaps")
    func growingPushesTheNeighbourOut() {
        let right = (id: UInt32(2), frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080))
        let origins = DisplayArrangement.origins(of: [right], afterResizing: laptop, to: CGSize(width: 1920, height: 1080))
        #expect(origins[2] == CGPoint(x: 1920, y: 0))
    }

    @Test("a display overlapping the resized one is not treated as sitting beyond its edge")
    func anOverlappingDisplayStays() {
        let overlapping = (id: UInt32(7), frame: CGRect(x: 1000, y: 500, width: 800, height: 600))
        let origins = DisplayArrangement.origins(of: [overlapping], afterResizing: laptop, to: CGSize(width: 960, height: 600))
        #expect(origins[7] == overlapping.frame.origin)
    }

    @Test("no other displays leaves nothing to place")
    func aLoneDisplayHasNoNeighbours() {
        #expect(DisplayArrangement.origins(of: [], afterResizing: laptop, to: CGSize(width: 960, height: 600)).isEmpty)
    }
}
