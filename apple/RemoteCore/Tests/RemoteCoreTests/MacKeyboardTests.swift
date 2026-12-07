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

    @Test("a second tap locks the modifier across keys, and a third lets it go")
    func doubleTapLocks() {
        var modifiers = OneShotModifiers()
        _ = modifiers.fingerDown(.shift, latched: [])
        _ = modifiers.fingerUp(.shift)
        let pressedAgain = modifiers.fingerDown(.shift, latched: .shift)
        let releasedOnSecondLift = modifiers.fingerUp(.shift)
        let afterFirstKey = modifiers.keyPressed(latched: .shift)
        let afterSecondKey = modifiers.keyPressed(latched: .shift)
        #expect(!pressedAgain)
        #expect(!releasedOnSecondLift)
        #expect(modifiers.locked == .shift)
        #expect(afterFirstKey.isEmpty)
        #expect(afterSecondKey.isEmpty)

        let pressedThird = modifiers.fingerDown(.shift, latched: .shift)
        let releasedThird = modifiers.fingerUp(.shift)
        #expect(!pressedThird)
        #expect(releasedThird)
        #expect(modifiers.locked.isEmpty)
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

    @Test("every key has a real keycode, and no two keys on a page share one")
    func keycodesAreRealAndUnique() {
        for page in [MacKeyboardLayout.Page.letters, .symbols] {
            var codes: [UInt16] = []
            for slot in MacKeyboardLayout.rows(for: page).flatMap(\.slots) {
                switch slot.key {
                case .character(let base, _, let code):
                    #expect(code != 0 || base == "a", "\(base) has no keycode")
                    codes.append(code)
                case .named(_, let code), .labelled(_, let code), .modifier(_, let code, _):
                    codes.append(code)
                case .space, .capsLock, .gap:
                    break
                }
            }
            #expect(Set(codes).count == codes.count, "a keycode repeats on \(page)")
        }
    }

    @Test("the letters page holds esc, the digits and the letters, row by row")
    func lettersPageRows() {
        let rows = MacKeyboardLayout.rows(for: .letters)
        let characters = rows.map { row in row.slots.compactMap { if case .character(let base, _, _) = $0.key { base } else { nil } }.joined() }
        #expect(characters == ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm", ""])
        #expect(rows[0].slots.first?.key == .labelled("esc", keyCode: 53))
    }

    @Test("the two pages together hold every US character and all twelve function keys")
    func pagesCoverTheKeyboard() {
        let keys = [MacKeyboardLayout.Page.letters, .symbols].flatMap { MacKeyboardLayout.rows(for: $0).flatMap(\.slots) }
        let characters = Set(keys.compactMap { if case .character(let base, _, _) = $0.key { base } else { nil } })
        let functionKeys = keys.filter { if case .labelled(let label, _) = $0.key { label.hasPrefix("F") } else { false } }
        #expect(characters == Set("abcdefghijklmnopqrstuvwxyz0123456789`-=[]\\;',./".map(String.init)))
        #expect(functionKeys.count == 12)
        #expect(MacKeyboardLayout.rows(for: .symbols)[0].height < 1)
    }

    @Test("every row of a page is as wide as the others, so the columns line up")
    func rowsShareOneWidth() {
        for page in [MacKeyboardLayout.Page.letters, .symbols] {
            for row in MacKeyboardLayout.rows(for: page) {
                #expect(abs(row.slots.reduce(0) { $0 + $1.width } - 12.5) < 0.001)
            }
        }
    }

    @Test("the symbols page has the arrows, home, end, page up and down, and forward delete")
    func symbolsPageNavigationKeys() {
        let codes = Set(MacKeyboardLayout.rows(for: .symbols).flatMap(\.slots).compactMap { slot -> UInt16? in
            switch slot.key {
            case .named(_, let code), .labelled(_, let code): code
            default: nil
            }
        })
        #expect(codes.isSuperset(of: [123, 124, 125, 126, 115, 119, 116, 121, 117]))
    }

    @Test("shift prints what a US Mac keyboard prints")
    func shiftedSymbols() {
        let keys = [MacKeyboardLayout.Page.letters, .symbols].flatMap { MacKeyboardLayout.rows(for: $0).flatMap(\.slots).map(\.key) }
        #expect(keys.contains(.character(base: "4", shifted: "$", keyCode: 21)))
        #expect(keys.contains(.character(base: "[", shifted: "{", keyCode: 33)))
        #expect(keys.contains(.character(base: "/", shifted: "?", keyCode: 44)))
    }
}
