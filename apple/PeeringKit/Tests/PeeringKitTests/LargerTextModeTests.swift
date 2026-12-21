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

    @Test func eachStepIsTheNextLargerSharpMode() {
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, step: 1) == laptop[1])
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, step: 2) == laptop[2])
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, step: 3) == laptop[3])
    }

    @Test func aStepPastTheLastStaysOnTheLast() {
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, step: 9) == laptop[3])
    }

    @Test func stepZeroChangesNothing() {
        #expect(LargerTextMode.choose(current: laptop[0], among: laptop, step: 0) == nil)
    }

    @Test func aNonRetinaModeIsNeverChosenBecauseItsTextIsBlurry() {
        let candidates = [laptop[0], laptop[4]]
        #expect(LargerTextMode.choose(current: laptop[0], among: candidates, step: 1) == nil)
        #expect(LargerTextMode.larger(than: laptop[0], among: candidates).isEmpty)
    }

    @Test func aModeOfAnotherShapeIsNeverChosen() {
        #expect(LargerTextMode.choose(current: retina(1512, 982), among: [retina(1024, 768)], step: 1) == nil)
    }

    @Test func aScreenAlreadyAtItsLargestHasNothingToChoose() {
        #expect(LargerTextMode.choose(current: laptop[3], among: laptop, step: 1) == nil)
        #expect(LargerTextMode.larger(than: laptop[3], among: laptop).isEmpty)
    }

    @Test func theNumberOfStepsIsTheNumberOfSharpModesSmallerThanTheCurrentOne() {
        #expect(LargerTextMode.larger(than: laptop[0], among: laptop).count == 3)
    }

    /// A notched laptop also lists 16:10 modes that leave the notch's strip black: close enough in shape to fill the gaps between its own.
    private var notched: [LargerTextMode.Mode] {
        [retina(1512, 982), retina(1512, 945), retina(1352, 878), retina(1352, 845), retina(1280, 800),
         retina(1147, 745), retina(1147, 716), retina(1024, 665), retina(1024, 640), retina(960, 600)]
    }

    @Test func modesOfAnearbyShapeAddFinerSteps() {
        let widths = LargerTextMode.larger(than: notched[0], among: notched).map(\.pointWidth)
        #expect(widths == [1352, 1280, 1147, 1024, 960])
    }

    @Test func ofTwoModesAtAboutTheSameSizeTheOneShapedLikeTheCurrentWins() {
        let steps = LargerTextMode.larger(than: notched[0], among: notched)
        #expect(steps[0] == retina(1352, 878))
        #expect(steps[2] == retina(1147, 745))
    }
}
