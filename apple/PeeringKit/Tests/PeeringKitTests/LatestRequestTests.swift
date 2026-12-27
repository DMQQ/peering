import Testing
@testable import PeeringKit

struct LatestRequestTests {
    @Test func aNewerRequestForTheSameKeyMakesTheOlderStale() {
        var requests = LatestRequest<String>()
        let older = requests.begin(for: "phone")
        let newer = requests.begin(for: "phone")
        #expect(!requests.isNewest(older, for: "phone"))
        #expect(requests.isNewest(newer, for: "phone"))
    }

    @Test func aSupersededRequestMayNotDeliverAndTheNewerStillMay() {
        var requests = LatestRequest<String>()
        let older = requests.begin(for: "phone")
        let newer = requests.begin(for: "phone")
        let olderDelivers = requests.finish(older, for: "phone")
        let newerDelivers = requests.finish(newer, for: "phone")
        #expect(!olderDelivers)
        #expect(newerDelivers)
    }

    @Test func requestsOfDifferentKeysLeaveEachOtherAlone() {
        var requests = LatestRequest<String>()
        let phone = requests.begin(for: "phone")
        let tablet = requests.begin(for: "tablet")
        #expect(requests.isNewest(phone, for: "phone"))
        let tabletDelivers = requests.finish(tablet, for: "tablet")
        let phoneDelivers = requests.finish(phone, for: "phone")
        #expect(tabletDelivers)
        #expect(phoneDelivers)
    }

    @Test func anAnswerIsDeliveredOnce() {
        var requests = LatestRequest<String>()
        let only = requests.begin(for: "phone")
        let first = requests.finish(only, for: "phone")
        let second = requests.finish(only, for: "phone")
        #expect(first)
        #expect(!second)
        #expect(!requests.isNewest(only, for: "phone"))
    }

    @Test func aFinishedRequestIsNotMistakenForALaterOne() {
        var requests = LatestRequest<String>()
        let first = requests.begin(for: "phone")
        _ = requests.finish(first, for: "phone")
        let second = requests.begin(for: "phone")
        #expect(first != second)
        #expect(!requests.isNewest(first, for: "phone"))
        #expect(requests.isNewest(second, for: "phone"))
    }

    @Test func cancellingAKeyMakesItsRunningRequestStale() {
        var requests = LatestRequest<String>()
        let running = requests.begin(for: "phone")
        let other = requests.begin(for: "tablet")
        requests.cancel(for: "phone")
        #expect(!requests.isNewest(running, for: "phone"))
        let delivers = requests.finish(running, for: "phone")
        #expect(!delivers)
        #expect(requests.isNewest(other, for: "tablet"))
    }
}
