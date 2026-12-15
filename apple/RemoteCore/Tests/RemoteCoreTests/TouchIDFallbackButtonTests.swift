import Testing

@testable import RemoteCore

@Suite("Choosing the Touch ID dialog's password button")
struct TouchIDFallbackButtonTests {
    @Test("with no button named as Cancel, the first is pressed, as macOS 26 lists Use Password first")
    func noCancelAttribute() {
        #expect(TouchIDFallbackButton.index(buttonCount: 2, cancelIndex: nil) == 0)
    }

    @Test("a dialog whose only button is Cancel is left alone")
    func onlyCancel() {
        #expect(TouchIDFallbackButton.index(buttonCount: 1, cancelIndex: nil) == nil)
        #expect(TouchIDFallbackButton.index(buttonCount: 1, cancelIndex: 0) == nil)
        #expect(TouchIDFallbackButton.index(buttonCount: 0, cancelIndex: nil) == nil)
    }

    @Test("when the window names its Cancel button, the other one is pressed wherever it is")
    func namedCancel() {
        #expect(TouchIDFallbackButton.index(buttonCount: 2, cancelIndex: 1) == 0)
        #expect(TouchIDFallbackButton.index(buttonCount: 2, cancelIndex: 0) == 1)
    }
}
