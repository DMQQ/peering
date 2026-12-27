import RemoteCore
import Testing

@testable import PeeringKit

struct PostedInputStateTests {
    /// A state with these modifiers already down.
    private func state(holding modifiers: Modifiers...) -> PostedInputState {
        var state = PostedInputState()
        for bit in modifiers { _ = state.setModifier(bit, down: true) }
        return state
    }

    @Test func aButtonThatWasPressedIsReleased() {
        var state = PostedInputState()
        state.press(.left)
        let released = state.release(.left)
        #expect(released)
    }

    @Test func aReleaseForAButtonNeverPressedPostsNothing() {
        var state = PostedInputState()
        state.press(.right)
        let released = state.release(.left)
        #expect(!released)
    }

    @Test func aSecondReleaseOfTheSameButtonPostsNothing() {
        var state = PostedInputState()
        state.press(.left)
        state.press(.left)
        let first = state.release(.left)
        let second = state.release(.left)
        #expect(first)
        #expect(!second)
    }

    @Test func aLateMouseUpAfterEverythingWasReleasedPostsNothing() {
        var state = PostedInputState()
        state.press(.left)
        _ = state.takeKeysAndButtons()
        let released = state.release(.left)
        #expect(!released)
    }

    @Test func aDragUsesTheNewestButtonStillDown() {
        var state = PostedInputState()
        #expect(state.newestButton == nil)
        state.press(.left)
        state.press(.right)
        #expect(state.newestButton == .right)
        _ = state.release(.right)
        #expect(state.newestButton == .left)
    }

    @Test func aKeyUpForAKeyNeverPressedPostsNothing() {
        var state = PostedInputState()
        state.keyDown(0, engaging: [])
        let released = state.keyUp(1)
        #expect(released == nil)
    }

    @Test func aKeyPressedAloneIsReleasedOnceWithNoModifiers() {
        var state = PostedInputState()
        state.keyDown(0, engaging: [])
        let first = state.keyUp(0)
        let second = state.keyUp(0)
        #expect(first == [])
        #expect(second == nil)
    }

    @Test func aLateKeyUpAfterEverythingWasReleasedPostsNothing() {
        var state = PostedInputState()
        state.keyDown(0, engaging: [.command])
        _ = state.takeKeysAndButtons()
        let released = state.keyUp(0)
        #expect(released == nil)
    }

    @Test func aChordsKeyUpReleasesWhatTheChordEngaged() {
        var state = PostedInputState()
        state.keyDown(9, engaging: [.command, .shift])
        state.keyDown(8, engaging: [])
        let plain = state.keyUp(8)
        let chord = state.keyUp(9)
        #expect(plain == [])
        #expect(chord == [.command, .shift])
    }

    @Test func aRepeatedKeyDownKeepsTheModifiersTheFirstPressEngaged() {
        var state = PostedInputState()
        state.keyDown(9, engaging: [.command])
        // The repeat engages nothing itself: command is already down.
        state.keyDown(9, engaging: [])
        let first = state.keyUp(9)
        let second = state.keyUp(9)
        #expect(first == [.command])
        #expect(second == nil)
    }

    @Test func aRepeatThatEngagesAnotherModifierReleasesBoth() {
        var state = PostedInputState()
        state.keyDown(9, engaging: [.command])
        state.keyDown(9, engaging: [.shift])
        let released = state.keyUp(9)
        #expect(released == [.command, .shift])
    }

    @Test func aModifierGoesDownOnce() {
        var state = PostedInputState()
        let first = state.setModifier(.command, down: true)
        let second = state.setModifier(.command, down: true)
        #expect(first)
        #expect(!second)
        #expect(state.modifiers == [.command])
    }

    @Test func aModifierComesUpOnce() {
        var state = state(holding: .command, .shift)
        let first = state.setModifier(.command, down: false)
        let second = state.setModifier(.command, down: false)
        #expect(first)
        #expect(!second)
        #expect(state.modifiers == [.shift])
    }

    @Test func aModifierThatIsNotDownHasNoReleaseToPost() {
        var state = PostedInputState()
        let released = state.setModifier(.option, down: false)
        #expect(!released)
    }

    @Test func aModifierLatchedFromThePhoneOutlivesAChordAndStillReleases() {
        var state = state(holding: .command)
        // The chord finds command down already, so it engaged nothing and its key-up releases nothing.
        state.keyDown(9, engaging: [])
        let engaged = state.keyUp(9)
        #expect(engaged == [])
        #expect(state.modifiers == [.command])
        let released = state.setModifier(.command, down: false)
        #expect(released)
    }

    @Test func leavingReleasesEveryKeyAndButtonNewestFirst() {
        var state = PostedInputState()
        state.press(.left)
        state.keyDown(0, engaging: [])
        state.press(.right)
        state.keyDown(1, engaging: [])
        let held = state.takeKeysAndButtons()
        #expect(held.keys == [1, 0])
        #expect(held.buttons == [.right, .left])
    }

    @Test func nothingIsLeftToReleaseASecondTime() {
        var state = PostedInputState()
        state.press(.left)
        state.keyDown(0, engaging: [])
        _ = state.takeKeysAndButtons()
        let again = state.takeKeysAndButtons()
        #expect(again.keys.isEmpty)
        #expect(again.buttons.isEmpty)
        #expect(state.newestButton == nil)
    }

    @Test func aModifierStaysRecordedUntilItIsLetGoItself() {
        var state = state(holding: .option, .shift)
        state.keyDown(0, engaging: [.shift])
        _ = state.takeKeysAndButtons()
        #expect(state.modifiers == [.option, .shift])
        let released = state.setModifier(.shift, down: false)
        #expect(released)
        #expect(state.modifiers == [.option])
    }
}
