import Foundation
import Testing

@testable import RemoteCore

@Suite("One tap of a key sent to the Mac")
struct KeyTapTests {
    @Test("a tap is a down then an up with the same modifiers")
    func downThenUp() {
        let press = KeyTap(keyCode: MacKeyCode.returnKey, latched: [])
        #expect(press.commands == [
            .keyDown(keyCode: MacKeyCode.returnKey, modifiers: []),
            .keyUp(keyCode: MacKeyCode.returnKey, modifiers: []),
        ])
    }

    /// The trackpad dock sent its keys with no modifiers, so a latched Command never reached them.
    @Test("a latched modifier rides along on the key, and on its release")
    func latchRidesAlong() {
        let press = KeyTap(keyCode: 123, latched: [.command])
        #expect(press.commands == [
            .keyDown(keyCode: 123, modifiers: [.command]),
            .keyUp(keyCode: 123, modifiers: [.command]),
        ])
    }

    @Test("the key's own modifiers and the latch combine")
    func ownAndLatchedCombine() {
        let press = KeyTap(keyCode: 8, modifiers: [.command], latched: [.control])
        #expect(press.modifiers == [.command, .control])
    }

    @Test("an exact press ignores the latch")
    func exactIgnoresLatch() {
        let paste = KeyTap.exactly(keyCode: MacKeyCode.v, modifiers: [.command])
        #expect(paste.modifiers == [.command])
    }

    @Test("releasing a set lets go of each held modifier once, with no flags on the release")
    func releases() {
        let modifiers: Modifiers = [.shift, .command]
        #expect(modifiers.releases == [
            .keyUp(keyCode: MacKeyCode.command, modifiers: []),
            .keyUp(keyCode: MacKeyCode.shift, modifiers: []),
        ])
    }

    @Test("releasing nothing sends nothing")
    func releasesNothing() {
        #expect(Modifiers().releases.isEmpty)
    }

    @Test("every held modifier has its own key")
    func heldKeysAreDistinct() {
        let codes = Set(Modifiers.heldKeys.map(\.keyCode))
        #expect(codes.count == Modifiers.heldKeys.count)
    }
}
