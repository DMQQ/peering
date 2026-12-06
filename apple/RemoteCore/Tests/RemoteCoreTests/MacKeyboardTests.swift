import Testing

@testable import RemoteCore

@Suite("The on-screen Mac keyboard")
struct MacKeyboardTests {
    @Test("a tapped modifier applies to the next key only")
    func tapIsOneShot() {
        var modifiers = OneShotModifiers()
        let pressed = modifiers.fingerDown(.command, latched: [])
        let releasedOnLift = modifiers.fingerUp(.command)
        let releasedAfterKey = modifiers.keyPressed(latched: .command)
        #expect(pressed)
        #expect(!releasedOnLift)
        #expect(releasedAfterKey == .command)
    }

    @Test("a held modifier stays on for every key pressed meanwhile, and lets go with the finger")
    func holdCoversSeveralKeys() {
        var modifiers = OneShotModifiers()
        _ = modifiers.fingerDown(.command, latched: [])
        let afterC = modifiers.keyPressed(latched: .command)
        let afterV = modifiers.keyPressed(latched: .command)
        let releasedOnLift = modifiers.fingerUp(.command)
        #expect(afterC.isEmpty)
        #expect(afterV.isEmpty)
        #expect(releasedOnLift)
    }

    @Test("tapping a latched modifier takes it off")
    func secondTapReleases() {
        var modifiers = OneShotModifiers()
        let pressed = modifiers.fingerDown(.option, latched: .option)
        let released = modifiers.fingerUp(.option)
        #expect(!pressed)
        #expect(released)
    }

    @Test("every letter and symbol key has a real keycode, and no two keys share one")
    func keycodesAreRealAndUnique() {
        for page in [MacKeyboardLayout.Page.letters, .symbols] {
            var codes: [UInt16] = []
            for slot in MacKeyboardLayout.rows(for: page).flatMap({ $0 }) {
                switch slot.key {
                case .character(let base, _, let code):
                    #expect(code != 0 || base == "a", "\(base) has no keycode")
                    codes.append(code)
                case .named(_, let code), .modifier(_, let code, _):
                    codes.append(code)
                case .space, .switchPage:
                    break
                }
            }
            #expect(Set(codes).count == codes.count, "a keycode repeats on \(page)")
        }
    }

    @Test("shift on the symbols page prints what a US Mac keyboard prints")
    func shiftedSymbols() {
        let symbols = MacKeyboardLayout.rows(for: .symbols).flatMap { $0 }
        let four = symbols.first { if case .character("4", _, _) = $0.key { true } else { false } }
        #expect(four?.key == .character(base: "4", shifted: "$", keyCode: 21))
    }
}
