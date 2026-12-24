import Testing
@testable import PeeringKit

@Suite struct TypingFocusRuleTests {
    @Test func keysForAWindowBehindAnotherAppBringItForwardFirst() {
        #expect(TypingFocusRule.needsRaise(owner: 10, frontmost: 20, frontmostIsOrdinaryApp: true))
    }

    @Test func nothingIsRaisedWhenTheShownAppIsAlreadyInFront() {
        #expect(!TypingFocusRule.needsRaise(owner: 10, frontmost: 10, frontmostIsOrdinaryApp: true))
    }

    @Test func aSystemPromptInFrontKeepsTheKeys() {
        #expect(!TypingFocusRule.needsRaise(owner: 10, frontmost: 20, frontmostIsOrdinaryApp: false))
    }

    @Test func withNothingKnownAboutEitherNothingIsMoved() {
        #expect(!TypingFocusRule.needsRaise(owner: nil, frontmost: 20, frontmostIsOrdinaryApp: true))
        #expect(!TypingFocusRule.needsRaise(owner: 10, frontmost: nil, frontmostIsOrdinaryApp: true))
    }
}
