import Testing

@testable import PeeringKit

@Suite struct SessionEvictionTests {
    private func session(
        _ clientID: String, silence: Double = 0, background: Bool = false,
        authorized: Bool = true, video: Bool = false, relay: Bool = false
    ) -> SessionEviction.Candidate {
        SessionEviction.Candidate(
            peer: SingleDevicePolicy.Peer(clientID: clientID, silence: silence, inBackground: background),
            isAuthorized: authorized, isVideoConnection: video, arrivedThroughRelay: relay
        )
    }

    /// Admission and eviction together, as the Mac runs them: decide when the newcomer says hello, end the losers once it is authorised.
    private func ended(newcomer: String, takesOver: Bool = false, others: [SessionEviction.Candidate]) -> [String]? {
        let authorized = others.filter(\.isAuthorized)
        let decision = SingleDevicePolicy.decide(newcomer: newcomer, others: authorized.map(\.peer), takesOver: takesOver)
        guard case .admit(let evicting) = decision else { return nil }
        return SessionEviction.endedByNewcomer(newcomer, evicting: evicting, others: others).map { others[$0].peer.clientID }
    }

    @Test func aPhoneKilledAndReopenedEndsTheSessionItLeftBehind() {
        #expect(ended(newcomer: "phone", others: [session("phone", silence: 5)]) == ["phone"])
        #expect(ended(newcomer: "phone", others: [session("phone", background: true)]) == ["phone"])
    }

    @Test func theSamePhonesLiveSessionIsLeftAloneWhileARaceIsStillSettling() {
        #expect(ended(newcomer: "phone", others: [session("phone", silence: 0.5)]) == [])
    }

    @Test func aSecondPhoneIsTurnedAwayWhileTheFirstIsActive() {
        #expect(ended(newcomer: "ipad", others: [session("phone", silence: 1)]) == nil)
    }

    @Test func takingOverEndsTheActivePhoneButNotItsVideoConnection() {
        let result = ended(newcomer: "ipad", takesOver: true, others: [session("phone"), session("phone", video: true)])
        #expect(result == ["phone"])
    }

    @Test func anUnpairedVisitorIsNeverEndedBySomeoneElseArriving() {
        #expect(ended(newcomer: "phone", others: [session("phone", silence: 60, authorized: false)]) == [])
    }

    @Test func theRelayCuttingOffEndsOnlyTheQuietRelayedSession() {
        #expect(SessionEviction.endedByRelayCut(session("a", silence: 3, relay: true)))
        #expect(!SessionEviction.endedByRelayCut(session("a", silence: 1, relay: true)))
        #expect(!SessionEviction.endedByRelayCut(session("a", silence: 30, relay: false)))
        #expect(!SessionEviction.endedByRelayCut(session("a", silence: 30, authorized: false, relay: true)))
    }
}
