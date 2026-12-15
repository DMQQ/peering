import CoreGraphics
import Testing

@testable import PeeringKit

struct CaretProbeTests {
    @Test func aSelectionIsMeasuredFromWhereItBegins() {
        let probes = CaretProbe.probes(location: 2, length: 3, text: "hello world")
        #expect(probes.first == CaretProbe.Probe(location: 2, length: 1, side: .before))
    }

    @Test func midTextTheCharacterBeforeIsMeasuredFirst() {
        let probes = CaretProbe.probes(location: 3, length: 0, text: "hello")
        #expect(probes == [
            CaretProbe.Probe(location: 2, length: 1, side: .after),
            CaretProbe.Probe(location: 3, length: 1, side: .before),
            CaretProbe.Probe(location: 3, length: 0, side: .before),
        ])
    }

    @Test func atTheStartOfALineTheBreakBeforeIsSkipped() {
        let probes = CaretProbe.probes(location: 3, length: 0, text: "ab\ncd")
        #expect(probes.first == CaretProbe.Probe(location: 3, length: 1, side: .before))
    }

    @Test func anEmptyFieldHasOnlyTheEmptyRange() {
        #expect(CaretProbe.probes(location: 0, length: 0, text: "") == [CaretProbe.Probe(location: 0, length: 0, side: .before)])
    }

    @Test func atTheEndOfTheTextNothingAfterIsMeasured() {
        let probes = CaretProbe.probes(location: 5, length: 0, text: "hello")
        #expect(probes == [
            CaretProbe.Probe(location: 4, length: 1, side: .after),
            CaretProbe.Probe(location: 5, length: 0, side: .before),
        ])
    }

    @Test func aCollapsedMarkerRangeIsTheCaret() {
        let point = CaretProbe.point(onMarkerBounds: CGRect(x: 461, y: 284, width: 0, height: 18), isCollapsed: true)
        #expect(point == CGPoint(x: 461, y: 293))
    }

    @Test func aRichFieldsWholeFrameIsNoCaret() {
        #expect(CaretProbe.point(onMarkerBounds: CGRect(x: 420, y: 277, width: 344, height: 154), isCollapsed: true) == nil)
    }

    @Test func markerBoundsWithoutHeightAreNoCaret() {
        #expect(CaretProbe.point(onMarkerBounds: CGRect(x: 60, y: 167, width: 0, height: 0), isCollapsed: true) == nil)
    }

    @Test func aSelectionsMarkerBoundsStartAtItsBeginning() {
        let point = CaretProbe.point(onMarkerBounds: CGRect(x: 100, y: 200, width: 80, height: 20), isCollapsed: false)
        #expect(point == CGPoint(x: 100, y: 210))
    }

    @Test func anEmptiedFieldDoesNotKeepTheLastCaret() {
        #expect(!CaretProbe.keepsLastCaret(for: ""))
    }

    @Test func aMissedReadInTextKeepsTheLastCaret() {
        #expect(CaretProbe.keepsLastCaret(for: "hello"))
        #expect(CaretProbe.keepsLastCaret(for: nil))
    }

    @Test func unreadTextIsMeasuredOnBothSides() {
        #expect(CaretProbe.probes(location: 2, length: 0, text: nil).count == 3)
    }

    @Test func theInsertionPointSitsOnTheSideMeasured() {
        let bounds = CGRect(x: 100, y: 40, width: 8, height: 16)
        #expect(CaretProbe.point(on: bounds, side: .before) == CGPoint(x: 100, y: 48))
        #expect(CaretProbe.point(on: bounds, side: .after) == CGPoint(x: 108, y: 48))
    }

    @Test func anUnmeasuredFieldStartsJustInsideItsLeadingEdge() {
        let wide = CGRect(x: 200, y: 300, width: 600, height: 24)
        #expect(CaretProbe.start(of: wide) == CGPoint(x: 206, y: 312))
    }

    @Test func aCaretAfterSpacesIsFoundFromTheLetterBeforeThem() {
        let probes = CaretProbe.probes(location: 4, length: 0, text: "hi  ")
        #expect(probes.first == CaretProbe.Probe(location: 1, length: 1, side: .after, skippedSpaces: 2))
    }

    @Test func spacesSkippedPushTheCaretOnByAThirdOfTheLineEach() {
        let letter = CGRect(x: 10, y: 0, width: 6, height: 30)
        let point = CaretProbe.point(on: letter, side: .after, skippingSpaces: 2)
        #expect(point == CGPoint(x: 36, y: 15))
    }

    /// Terminal's numbers for "hello world" with the cursor one undrawn cell past the "d": the offset is the next line's start, and the break before it spans to the window's edge at 657.
    @Test func aCursorPastItsLinesDrawnTextIsFoundFromTheBreaksStart() {
        let probes = CaretProbe.probes(location: 252, length: 0, text: nil, isPastLineEnd: true)
        #expect(probes == [CaretProbe.Probe(location: 251, length: 1, side: .before, skippedSpaces: 1)])
        let lineBreak = CGRect(x: 174, y: 173, width: 483, height: 14)
        let point = CaretProbe.point(on: lineBreak, side: .before, skippingSpaces: 1)
        let cellAfterText: ClosedRange<CGFloat> = 174...181
        #expect(cellAfterText.contains(point.x))
        #expect(point.y == 180)
    }

    @Test func aCursorOnItsOwnLineIsMeasuredAsBefore() {
        #expect(CaretProbe.probes(location: 252, length: 0, text: nil, isPastLineEnd: false).count == 3)
    }

    @Test func spacesWithNothingBeforeThemFallBackToTheOtherProbes() {
        let probes = CaretProbe.probes(location: 2, length: 0, text: "  ")
        #expect(probes.allSatisfy { $0.skippedSpaces == 0 })
    }
}

