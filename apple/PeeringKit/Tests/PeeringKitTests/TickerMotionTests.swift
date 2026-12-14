import Testing

@testable import PeeringKit

@Suite("A line too wide for its slot slides across it, and one that fits stays put")
struct TickerMotionTests {
    private let motion = TickerMotion(pointsPerSecond: 20, gap: 30, rest: 2, slack: 12)

    @Test func aLineThatFitsDoesNotSlide() {
        #expect(!motion.slides(contentWidth: 180, availableWidth: 200, wasSliding: false))
        #expect(motion.slides(contentWidth: 201, availableWidth: 200, wasSliding: false))
    }

    @Test func aLineNotYetMeasuredDoesNotSlide() {
        #expect(!motion.slides(contentWidth: 300, availableWidth: 0, wasSliding: true))
    }

    @Test func aSlidingLineKeepsSlidingWhileItsFiguresChangeWidthAroundTheLimit() {
        #expect(motion.slides(contentWidth: 195, availableWidth: 200, wasSliding: true))
        #expect(!motion.slides(contentWidth: 195, availableWidth: 200, wasSliding: false))
        #expect(!motion.slides(contentWidth: 187, availableWidth: 200, wasSliding: true))
    }

    @Test func aLineRestsAtItsStartBeforeItMoves() {
        #expect(motion.offset(sinceCrossingBegan: 0) == 0)
        #expect(motion.offset(sinceCrossingBegan: 1.9) == 0)
        #expect(motion.offset(sinceCrossingBegan: 3) == 20)
    }

    @Test func theOffsetDoesNotDependOnHowWideTheLineIs() {
        // The jump this replaced: at the same instant a line two points wider was drawn tens of points away.
        let instant = 9.0
        #expect(motion.offset(sinceCrossingBegan: instant) == 140)
        #expect(!motion.crossingIsDone(sinceCrossingBegan: instant, contentWidth: 300))
        #expect(!motion.crossingIsDone(sinceCrossingBegan: instant, contentWidth: 302))
    }

    @Test func aCrossingEndsWhenTheCopyReachesTheStart() {
        // 300 wide plus a gap of 30, at 20 a second after 2 s of rest.
        #expect(!motion.crossingIsDone(sinceCrossingBegan: 18.4, contentWidth: 300))
        #expect(motion.crossingIsDone(sinceCrossingBegan: 18.5, contentWidth: 300))
    }

    @Test func theLeadingEdgeIsWholeAtRestFadesAsTheLineLeavesAndIsWholeAgainAsTheCopyArrives() {
        #expect(motion.leadingEdgeOpacity(offset: 0, contentWidth: 300, fadeWidth: 10) == 1)
        #expect(motion.leadingEdgeOpacity(offset: 5, contentWidth: 300, fadeWidth: 10) == 0.5)
        #expect(motion.leadingEdgeOpacity(offset: 150, contentWidth: 300, fadeWidth: 10) == 0)
        #expect(motion.leadingEdgeOpacity(offset: 325, contentWidth: 300, fadeWidth: 10) == 0.5)
        #expect(motion.leadingEdgeOpacity(offset: 330, contentWidth: 300, fadeWidth: 10) == 1)
    }
}
