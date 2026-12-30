import CoreGraphics
import PeeringKit
import Testing

struct TabStripWindowTests {
    /// Dragged part of the way from Terminals to Agents and let go: the strip stayed 0.3 of a tab along, with Agents cut off at its edge.
    @Test func aStripLetGoPartWayRestsOnWholeTabs() {
        let dragged = TabStripWindow.start(kept: 1, bubble: 0.3, count: 3)
        #expect(dragged == 0.3)
        #expect(TabStripWindow.resting(kept: dragged, tab: 1, count: 3) == 0)
    }

    @Test(arguments: [0, 0.1, 0.3, 0.5, 0.7, 1] as [Double], [0, 1, 2])
    func aRestingStripAlwaysShowsItsTabWhole(kept: Double, tab: Int) {
        let start = TabStripWindow.resting(kept: kept, tab: tab, count: 3)
        #expect(start == 0 || start == 1)
        #expect(CGFloat(tab) - start == 0 || CGFloat(tab) - start == 1)
    }

    @Test func theStripStaysPutUntilTheBubbleReachesItsEdge() {
        #expect(TabStripWindow.start(kept: 1, bubble: 1.4, count: 3) == 1)
        #expect(TabStripWindow.start(kept: 0, bubble: 1.5, count: 3) == 0.5)
    }
}
