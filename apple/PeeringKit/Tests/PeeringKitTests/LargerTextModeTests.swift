import Testing

@testable import PeeringKit

@Suite struct LargerTextModeTests {
    private func retina(_ width: Int, _ height: Int) -> LargerTextMode.Mode {
        .init(pointWidth: width, pointHeight: height, pixelWidth: width * 2, pixelHeight: height * 2)
    }

    private let laptop = [
        LargerTextMode.Mode(pointWidth: 1512, pointHeight: 982, pixelWidth: 3024, pixelHeight: 1964),
        .init(pointWidth: 1352, pointHeight: 878, pixelWidth: 2704, pixelHeight: 1756),
        .init(pointWidth: 1147, pointHeight: 745, pixelWidth: 2294, pixelHeight: 1490),
        .init(pointWidth: 1024, pointHeight: 665, pixelWidth: 2048, pixelHeight: 1330),
        .init(pointWidth: 1147, pointHeight: 745, pixelWidth: 1147, pixelHeight: 745),
    ]

    @Test func aLaptopAtItsDefaultGetsTheLargestModeAboutAThirdBigger() {
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop) == laptop[2])
    }

    @Test func aNonRetinaModeIsNeverChosenBecauseItsTextIsBlurry() {
        let candidates = [laptop[0], laptop[4]]
        #expect(LargerTextMode.choose(current: laptop[0], among: candidates) == nil)
    }

    @Test func aModeOfAnotherShapeIsNeverChosen() {
        #expect(LargerTextMode.choose(current: retina(1512, 982), among: [retina(1024, 768)]) == nil)
    }

    @Test func withNothingFarEnoughTheSmallestLargerModeIsUsed() {
        #expect(LargerTextMode.choose(current: laptop[0], among: [laptop[1]]) == laptop[1])
    }

    @Test func aScreenAlreadyAtItsLargestHasNothingToChoose() {
        #expect(LargerTextMode.choose(current: laptop[3], among: laptop) == nil)
    }

    @Test func theLargestLevelTakesTheSmallestModeOfTheSameShape() {
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, level: 2) == laptop[3])
    }

    @Test func theLargestLevelStillNeverTakesABlurryOrOddShapedMode() {
        #expect(LargerTextMode.choose(current: retina(1512, 982), among: [retina(1024, 768)], level: 2) == nil)
    }
}
