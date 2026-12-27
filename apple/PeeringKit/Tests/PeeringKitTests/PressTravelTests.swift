import CoreGraphics
import Testing

@testable import PeeringKit

struct PressTravelTests {
    private func travel(from origin: CGPoint = .zero, through points: CGPoint...) -> PressTravel {
        var travel = PressTravel(from: origin)
        for point in points { travel.moved(to: point) }
        return travel
    }

    @Test func aPressThatNeverMovesIsAClick() {
        #expect(!travel().isDrag)
    }

    @Test func travelOfExactlyTheThresholdIsStillAClick() {
        #expect(!travel(through: CGPoint(x: PressTravel.dragThreshold, y: 0)).isDrag)
        #expect(!travel(through: CGPoint(x: 0, y: 4)).isDrag)
    }

    @Test func travelPastTheThresholdIsADrag() {
        #expect(travel(through: CGPoint(x: 4.01, y: 0)).isDrag)
        #expect(travel(through: CGPoint(x: 0, y: 5)).isDrag)
    }

    @Test func travelUpOrLeftCountsLikeTravelDownOrRight() {
        #expect(!travel(through: CGPoint(x: -4, y: 0)).isDrag)
        #expect(travel(through: CGPoint(x: -4.5, y: 0)).isDrag)
        #expect(!travel(through: CGPoint(x: 0, y: -4)).isDrag)
        #expect(travel(through: CGPoint(x: 0, y: -4.5)).isDrag)
    }

    @Test func diagonalTravelIsMeasuredAlongTheDiagonal() {
        // Each axis is inside the threshold; the distance, about 4.24, is not.
        #expect(travel(through: CGPoint(x: 3, y: 3)).isDrag)
        #expect(travel(through: CGPoint(x: -3, y: 3)).isDrag)
        // About 3.96.
        #expect(!travel(through: CGPoint(x: 2.8, y: -2.8)).isDrag)
    }

    @Test func travelIsMeasuredFromWhereTheButtonWentDown() {
        let origin = CGPoint(x: 100, y: 200)
        #expect(!travel(from: origin, through: CGPoint(x: 103, y: 200)).isDrag)
        #expect(travel(from: origin, through: CGPoint(x: 103, y: 200), CGPoint(x: 106, y: 200)).isDrag)
    }

    @Test func aTremorBackAndForthNeverAddsUpToADrag() {
        let shake = travel(through: CGPoint(x: 3, y: 0), CGPoint(x: -3, y: 0), CGPoint(x: 3, y: 0), CGPoint(x: -3, y: 0))
        #expect(!shake.isDrag)
    }

    @Test func aDragThatComesBackToItsStartIsStillADrag() {
        #expect(travel(through: CGPoint(x: 20, y: 0), .zero).isDrag)
    }
}
