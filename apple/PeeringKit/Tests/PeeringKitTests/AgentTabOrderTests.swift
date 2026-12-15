import Foundation
import Testing

@testable import PeeringKit

@Suite("The order of open chats")
struct AgentTabOrderTests {
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    @Test func theRememberedOrderWinsAndNewChatsFollowIt() {
        #expect(AgentTabOrder.applied([c, a], to: [a, b, c, d]) == [c, a, b, d])
    }

    @Test func aChatThatIsGoneLeavesNoGap() {
        #expect(AgentTabOrder.applied([d, c, a], to: [a, c]) == [c, a])
    }

    @Test func draggingForwardLandsAfterTheTarget() {
        #expect(AgentTabOrder.moving(a, onto: c, in: [a, b, c, d]) == [b, c, a, d])
    }

    @Test func draggingBackwardLandsBeforeTheTarget() {
        #expect(AgentTabOrder.moving(d, onto: b, in: [a, b, c, d]) == [a, d, b, c])
    }

    @Test func droppingOnItselfOrAStrangerChangesNothing() {
        #expect(AgentTabOrder.moving(a, onto: a, in: [a, b]) == [a, b])
        #expect(AgentTabOrder.moving(a, onto: c, in: [a, b]) == [a, b])
    }
}
