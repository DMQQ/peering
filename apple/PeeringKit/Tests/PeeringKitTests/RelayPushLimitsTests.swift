import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct RelayPushLimitsTests {
    private func fit(title: String = "t", body: String = "b", source: String? = nil, action: RelayPushAction? = nil) -> RelayPushLimits.Fitted {
        RelayPushLimits.fit(title: title, body: body, source: source, action: action)
    }

    @Test func aLongBodyOfThreeByteCharactersFitsAndEndsInTheEllipsis() {
        let result = fit(body: String(repeating: "\u{65E5}", count: 300)).body
        #expect(result.utf8.count <= 512)
        #expect(String(data: Data(result.utf8), encoding: .utf8) == result)
        #expect(result.hasSuffix("\u{2026}"))
    }

    @Test func textUnderTheLimitIsUnchanged() {
        #expect(fit(title: "Done", body: "All good").body == "All good")
        #expect(fit(title: "Done").title == "Done")
    }

    @Test func aBodyExactlyAtTheLimitIsUnchanged() {
        let body = String(repeating: "a", count: 512)
        #expect(fit(body: body).body == body)
    }

    @Test func oneByteOverIsCut() {
        let result = fit(body: String(repeating: "a", count: 513)).body
        #expect(result.utf8.count <= 512)
        #expect(result.hasSuffix("\u{2026}"))
    }

    @Test func anEmojiSequenceAtTheBoundaryIsNotSplit() {
        let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
        let result = fit(body: String(repeating: "a", count: 505) + family + family).body
        #expect(result.utf8.count <= 512)
        #expect(!result.contains("\u{200D}") || result.contains(family))
        #expect(result.dropLast().allSatisfy { $0 == "a" || String($0) == family })
    }

    @Test func titleAndSourceHaveTheirOwnLimits() {
        let result = fit(title: String(repeating: "t", count: 300), source: String(repeating: "s", count: 200))
        #expect(result.title.utf8.count == 256)
        #expect(result.source?.utf8.count == 128)
        #expect(fit(source: nil).source == nil)
    }

    @Test func anOptionThatDoesNotFitIsShortened() {
        let action = RelayPushAction(category: "peering.agent.approval.x", sessionID: "s", approvalID: "a", answers: ["ok", String(repeating: "\u{00E9}", count: 100)])
        let answers = fit(action: action).action?.answers ?? []
        #expect(answers.count == 2)
        #expect(answers[0] == "ok")
        #expect(answers[1].utf8.count <= 160)
    }

    @Test func tooManyOptionsOrAQuestionThatDoesNotFitAreLeftOut() {
        let long = RelayPushQuestion(question: String(repeating: "q", count: 600), answers: ["a"])
        let action = RelayPushAction(category: "peering.agent.approval.x", sessionID: "s", approvalID: "a", answers: ["1", "2", "3", "4", "5"], questions: [long])
        let result = fit(action: action).action
        #expect(result?.answers == [])
        #expect(result?.questions == [])
    }

    @Test func anActionWhoseIDsDoNotFitIsDropped() {
        let action = RelayPushAction(category: "peering.agent.approval.x", sessionID: String(repeating: "s", count: 129), approvalID: "a")
        #expect(fit(action: action).action == nil)
    }
}

struct RelayErrorDispositionTests {
    @Test(arguments: ["invalid", "protocol", "tooManyRequests", "deviceRefused", "proofStale", "unauthorized", "anything"])
    func everyErrorBeforeRegisteredRefusesTheRegistration(code: String) {
        #expect(RelayErrorDisposition.decide(code: RelayErrorCode(rawValue: code), registered: false) == .registrationRefused)
    }

    @Test func unauthorizedAfterRegisteredMeansRegisterAgain() {
        #expect(RelayErrorDisposition.decide(code: .unauthorized, registered: true) == .registrationRefused)
    }

    @Test(arguments: ["invalid", "protocol", "tooManyRequests", "peerAddressUnknown", "somethingNew"])
    func otherErrorsAfterRegisteredRefuseOneRequest(code: String) {
        #expect(RelayErrorDisposition.decide(code: RelayErrorCode(rawValue: code), registered: true) == .requestRefused)
    }
}
