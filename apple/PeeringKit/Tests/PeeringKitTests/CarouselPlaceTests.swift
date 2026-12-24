import Testing
@testable import PeeringKit

@Suite struct CarouselPlaceTests {
    @Test func theChosenOneIsInTheMiddleAndItsNeighboursAreEitherSide() {
        #expect(CarouselPlace.offset(of: 2, from: 2, count: 6) == 0)
        #expect(CarouselPlace.offset(of: 1, from: 2, count: 6) == -1)
        #expect(CarouselPlace.offset(of: 3, from: 2, count: 6) == 1)
    }

    @Test func theEndsMeetSoThereIsAlwaysOneOnEachSide() {
        #expect(CarouselPlace.offset(of: 5, from: 0, count: 6) == -1)
        #expect(CarouselPlace.offset(of: 0, from: 5, count: 6) == 1)
    }

    @Test func nothingIsFurtherThanHalfWayRound() {
        for index in 0..<6 {
            #expect((-3...2).contains(CarouselPlace.offset(of: index, from: 0, count: 6)))
        }
    }

    @Test func anEmptyCarouselHasNoPlaces() {
        #expect(CarouselPlace.offset(of: 0, from: 0, count: 0) == 0)
    }
}
