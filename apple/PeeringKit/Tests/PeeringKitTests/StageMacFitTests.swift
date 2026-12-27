import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("How large the Mac on the connecting and reconnecting screens is drawn")
struct StageMacFitTests {
    private let aspect: CGFloat = 1512.0 / 982.0

    private func height(_ size: CGSize, top: CGFloat = 200, bottom: CGFloat = 250, beside: Bool = false) -> CGFloat? {
        StageMacFit.displayHeight(in: size, topReserve: top, bottomReserve: bottom, aspect: aspect, isBeside: beside)
    }

    @Test("on a tall phone the width decides the Mac's size")
    func widthLimitsATallPhone() throws {
        let fitted = try #require(height(CGSize(width: 430, height: 839)))
        #expect(abs(fitted - 430 * 0.84 / aspect) < 0.001)
    }

    @Test("on a short phone the Mac shrinks to the room between the words and stays clear of both")
    func aShortPhoneShrinksTheMac() throws {
        let size = CGSize(width: 375, height: 647)
        let fitted = try #require(height(size))
        let drawn = fitted * StageMacFit.frameToDisplay
        #expect(size.height / 2 - drawn / 2 >= 200 - 0.001)
        #expect(size.height / 2 + drawn / 2 <= size.height - 250 + 0.001)
    }

    @Test("with less room than the smallest Mac, as under a keyboard, there is no Mac at all")
    func noMacBelowTheMinimum() {
        #expect(height(CGSize(width: 430, height: 410)) == nil)
        #expect(height(CGSize(width: 375, height: 647), bottom: 420) == nil)
    }

    @Test("the smallest Mac drawn is the minimum, never a smaller one")
    func theMinimumIsTheFloor() throws {
        let enough = 2 * (250 + StageMacFit.smallestDisplayHeight * StageMacFit.frameToDisplay / 2)
        let fitted = try #require(height(CGSize(width: 430, height: enough + 0.5)))
        #expect(abs(fitted - StageMacFit.smallestDisplayHeight) < 1)
        #expect(height(CGSize(width: 430, height: enough - 2)) == nil)
    }

    @Test("beside the words on a sideways phone the reserves do not apply")
    func besideTheWordsTheReservesDoNotApply() throws {
        let fitted = try #require(height(CGSize(width: 667, height: 375), beside: true))
        #expect(abs(fitted - 667 * 0.44 / aspect) < 0.001)
    }

    @Test("words that measure more than their fixed room push the reserve out, with air between")
    func measuredWordsWidenTheReserve() {
        #expect(StageMacFit.reserve(measured: 180, fixed: 250) == 250)
        #expect(StageMacFit.reserve(measured: 250, fixed: 250) == 250)
        #expect(StageMacFit.reserve(measured: 400, fixed: 250) == 400 + StageMacFit.gap)
    }

    @Test("a mark with no Mac to carry it is drawn only where it clears the words")
    func aBareMarkNeedsItsRoom() {
        let size = CGSize(width: 375, height: 647)
        #expect(StageMacFit.markFits(diameter: 58, in: size, topReserve: 200, bottomReserve: 250, isBeside: false))
        #expect(!StageMacFit.markFits(diameter: 58, in: size, topReserve: 200, bottomReserve: 300, isBeside: false))
        #expect(StageMacFit.markFits(diameter: 58, in: size, topReserve: 200, bottomReserve: 300, isBeside: true))
    }
}
