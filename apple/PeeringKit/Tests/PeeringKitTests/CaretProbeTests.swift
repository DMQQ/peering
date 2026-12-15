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
}
