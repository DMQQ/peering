import Testing

@testable import PeeringKit

@Suite("Keys that finish a combo")
struct ComboKeysTests {
    @Test("every key has its own keycode")
    func keycodesAreUnique() {
        #expect(Set(ComboKeys.all.map(\.keyCode)).count == ComboKeys.all.count)
    }

    @Test("the keys a screenshot and copy use map to the Mac's keycodes")
    func knownKeycodes() {
        #expect(ComboKeys.all.first { $0.label == "4" }?.keyCode == 21)
        #expect(ComboKeys.all.first { $0.label == "C" }?.keyCode == 8)
        #expect(ComboKeys.all.first { $0.label == "space" }?.keyCode == 49)
    }

    @Test("a typed character becomes a keystroke in keycode mode or while a modifier is latched")
    func typedCharacterRoute() {
        #expect(!ComboKeys.typesAsKeystroke(keycodeMode: false, anyModifierLatched: false))
        #expect(ComboKeys.typesAsKeystroke(keycodeMode: false, anyModifierLatched: true))
        #expect(ComboKeys.typesAsKeystroke(keycodeMode: true, anyModifierLatched: false))
    }
}
