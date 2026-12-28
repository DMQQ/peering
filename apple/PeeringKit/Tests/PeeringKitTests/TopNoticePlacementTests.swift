import CoreGraphics
import Testing

@testable import PeeringKit

@Suite struct TopNoticePlacementTests {
    private let portrait = CGRect(x: 0, y: 62, width: 402, height: 778)
    private let landscape = CGRect(x: 62, y: 0, width: 750, height: 381)

    @Test func withNothingInTheWayItSitsAtTheTopInsideTheMargins() {
        let placement = TopNoticePlacement.placement(in: portrait, clearOf: [], maximumWidth: 460)

        #expect(placement == TopNoticePlacement(top: 68, minX: 12, width: 378))
    }

    @Test func aBarAcrossTheMiddlePutsItUnderTheBar() {
        let bar = CGRect(x: 0, y: 62, width: 402, height: 64)
        let placement = TopNoticePlacement.placement(in: portrait, clearOf: [bar], maximumWidth: 460)

        #expect(placement.top == 132)
        #expect(placement.minX == 12)
        #expect(placement.width == 378)
    }

    @Test func theLowestOfSeveralBarsDecidesTheTop() {
        let bar = CGRect(x: 0, y: 62, width: 402, height: 64)
        let tabs = CGRect(x: 20, y: 132, width: 362, height: 40)
        let placement = TopNoticePlacement.placement(in: portrait, clearOf: [tabs, bar], maximumWidth: 460)

        #expect(placement.top == 178)
    }

    @Test func columnsAtTheSidesKeepItBetweenThemAtTheTop() {
        let status = CGRect(x: 70, y: 8, width: 62, height: 250)
        let rail = CGRect(x: 742, y: 8, width: 62, height: 365)
        let placement = TopNoticePlacement.placement(in: landscape, clearOf: [status, rail], maximumWidth: 900)

        #expect(placement.top == 6)
        #expect(placement.minX == 138)
        #expect(placement.width == 598)
    }

    @Test func aWiderGapThanTheCapCentresItInTheGap() {
        let status = CGRect(x: 70, y: 8, width: 62, height: 250)
        let rail = CGRect(x: 742, y: 8, width: 62, height: 365)
        let placement = TopNoticePlacement.placement(in: landscape, clearOf: [status, rail], maximumWidth: 460)

        #expect(placement.width == 460)
        #expect(placement.minX == 207)
    }

    @Test func aFrameLeftFromTheOtherOrientationIsIgnored() {
        let staleRail = CGRect(x: 742, y: 8, width: 62, height: 365)
        let placement = TopNoticePlacement.placement(in: portrait, clearOf: [staleRail], maximumWidth: 460)

        #expect(placement == TopNoticePlacement(top: 68, minX: 12, width: 378))
    }

    @Test func aColumnThatEndsAboveTheBarDoesNotNarrowIt() {
        let bar = CGRect(x: 0, y: 62, width: 402, height: 64)
        let corner = CGRect(x: 346, y: 70, width: 48, height: 48)
        let placement = TopNoticePlacement.placement(in: portrait, clearOf: [bar, corner], maximumWidth: 460)

        #expect(placement.top == 132)
        #expect(placement.width == 378)
    }

    @Test func columnsThatLeaveNoRoomGiveNoWidthRatherThanANegativeOne() {
        let left = CGRect(x: 62, y: 0, width: 370, height: 300)
        let right = CGRect(x: 440, y: 0, width: 372, height: 300)
        let placement = TopNoticePlacement.placement(in: landscape, clearOf: [left, right], maximumWidth: 460)

        #expect(placement.width == 0)
    }
}
