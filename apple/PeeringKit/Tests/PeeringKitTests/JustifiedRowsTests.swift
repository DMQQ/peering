import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Packing windows into rows")
struct JustifiedRowsTests {
    @Test("a full row is scaled so its pictures and gaps are exactly the width")
    func fullRowFillsTheWidth() {
        let rows = JustifiedRows.pack(aspects: [1.6, 1.6, 1.6, 1.6, 1.6, 1.6], width: 300, targetHeights: [100], gap: 8)
        let first = rows[0]
        let used = first.indices.map { [1.6, 1.6, 1.6, 1.6, 1.6, 1.6][$0] * first.height }.reduce(0, +) + 8 * CGFloat(first.indices.count - 1)
        #expect(abs(used - 300) < 0.001)
    }

    @Test("every picture lands in exactly one row, in order")
    func everyPictureOnce() {
        let aspects: [CGFloat] = [0.5, 2.4, 1.6, 1.0, 0.8, 1.7, 1.3, 0.6, 2.0]
        let rows = JustifiedRows.pack(aspects: aspects, width: 320, targetHeights: [90, 120, 80], gap: 8)
        #expect(rows.flatMap { Array($0.indices) } == Array(aspects.indices))
    }

    @Test("a lone picture is not stretched into a banner")
    func loneRowIsCapped() {
        let rows = JustifiedRows.pack(aspects: [2.4], width: 320, targetHeights: [100], gap: 8)
        #expect(rows == [JustifiedRows.Row(indices: 0 ..< 1, height: 100 * JustifiedRows.stretchLimit)])
    }

    @Test("a wide picture that would crush the row below the limit starts the next row")
    func wideOneMovesDown() {
        // Two square tiles at 100 are 208 wide; a 2.4 tile after them would shrink the row to under 0.74 of its target.
        let rows = JustifiedRows.pack(aspects: [1.0, 1.0, 2.4, 1.0], width: 240, targetHeights: [100], gap: 8)
        #expect(rows[0].indices == 0 ..< 2)
        #expect(rows[1].indices.contains(2))
    }

    @Test("rows take their target heights in turn, so the layout is loose")
    func targetsCycle() {
        let rows = JustifiedRows.pack(aspects: Array(repeating: 1.0, count: 12), width: 200, targetHeights: [60, 100], gap: 0)
        // At 60 the fourth square goes past 200 and shrinks the row to 50; at 100 two squares are exactly 200.
        #expect(rows.map(\.height) == [50, 100, 50, 100])
        #expect(rows.map(\.indices.count) == [4, 2, 4, 2])
    }

    @Test("nothing to pack gives no rows")
    func emptyInput() {
        #expect(JustifiedRows.pack(aspects: [], width: 300, targetHeights: [100], gap: 8).isEmpty)
        #expect(JustifiedRows.pack(aspects: [1], width: 0, targetHeights: [100], gap: 8).isEmpty)
    }

    @Test("a picture wider than the whole row is shrunk to the width, not left overflowing")
    func tooWideForTheRowShrinks() {
        let rows = JustifiedRows.pack(aspects: [2.5], width: 150, targetHeights: [100], gap: 8)
        #expect(abs(rows[0].height * 2.5 - 150) < 0.001)
    }

    @Test("a picture that does not fit the row is never dropped when the next one is also wide")
    func twoWideOnesEachGetARow() {
        let rows = JustifiedRows.pack(aspects: [2.5, 2.5], width: 200, targetHeights: [100], gap: 8)
        #expect(rows.map(\.indices) == [0 ..< 1, 1 ..< 2])
    }
}
