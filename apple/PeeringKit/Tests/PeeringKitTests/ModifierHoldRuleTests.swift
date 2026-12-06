import Testing

@testable import PeeringKit

@Suite("Holding or tapping a modifier key")
struct ModifierHoldRuleTests {
    @Test("a tap latches a modifier, and a second tap releases it")
    func tapToggles() {
        #expect(!ModifierHoldRule.releasesOnLift(wasLatchedAtPress: false, keysPressedWhileHeld: false))
        #expect(ModifierHoldRule.releasesOnLift(wasLatchedAtPress: true, keysPressedWhileHeld: false))
    }

    @Test("holding a modifier while pressing keys is a combo that lets go with the finger")
    func holdIsACombo() {
        #expect(ModifierHoldRule.releasesOnLift(wasLatchedAtPress: false, keysPressedWhileHeld: true))
    }

    @Test("a modifier latched beforehand stays latched through a hold")
    func latchSurvivesAHold() {
        #expect(!ModifierHoldRule.releasesOnLift(wasLatchedAtPress: true, keysPressedWhileHeld: true))
    }

    @Test("only modifier keycodes count as modifiers")
    func modifierKeycodes() {
        #expect(ModifierHoldRule.isModifierKey(55))
        #expect(ModifierHoldRule.isModifierKey(59))
        #expect(!ModifierHoldRule.isModifierKey(0))
        #expect(!ModifierHoldRule.isModifierKey(36))
    }
}
