import Testing

@testable import PeeringKit

struct InputCommandTests {
    private typealias Kind = InputCommand.Kind

    private func kinds(where holds: (Kind) -> Bool) -> Set<Kind> {
        Set(Kind.allCases.filter(holds))
    }

    /// Looking around a window on another desktop leaves the Mac where it is, and a release never begins a wait of its own.
    @Test func onlyAPressAScrollOrTypingStartsAnInteraction() {
        #expect(kinds(where: \.startsInteraction) == [.buttonDown, .scroll, .keyDown, .text])
    }

    @Test func aScrollDoesNotNeedTheKeyboardToBeOnItsWindow() {
        #expect(kinds(where: \.needsFocus) == [.buttonDown, .keyDown, .text])
    }

    @Test func onlyAKeyPressAndTextAreTyping() {
        #expect(kinds(where: \.isTyping) == [.keyDown, .text])
    }

    /// The gate asks the narrower question only once the wider one said yes.
    @Test func typingNeedsFocusAndWhatNeedsFocusStartsAnInteraction() {
        for kind in Kind.allCases {
            if kind.isTyping { #expect(kind.needsFocus, "\(kind)") }
            if kind.needsFocus { #expect(kind.startsInteraction, "\(kind)") }
        }
    }
}
