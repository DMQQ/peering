import PeeringKit
import Testing

struct ConnectChecklistTests {
    @Test func theFirstStepIsUnderWayBeforeAnythingIsReached() {
        #expect(ConnectChecklist(reached: 0).rows.map(\.state) == [.current, .pending, .pending])
    }

    @Test func finishedStepsAreTickedAndTheNextOneIsUnderWay() {
        #expect(ConnectChecklist(reached: 2).rows.map(\.state) == [.done, .done, .current])
    }

    @Test func everyStepIsTickedOnceThePictureArrives() {
        #expect(ConnectChecklist(reached: 3).rows.map(\.state) == [.done, .done, .done])
    }
}
