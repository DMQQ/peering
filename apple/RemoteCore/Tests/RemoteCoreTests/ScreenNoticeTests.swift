import Foundation
import Testing

@testable import RemoteCore

@Suite("Why the Mac's screen cannot be seen")
struct ScreenNoticeTests {
    @Test("a locked Mac is said first, whatever the display is doing",
          arguments: [nil, ScreenNotice.DisplayState.offline, .online(awake: false), .online(awake: true)])
    func lockedWins(_ display: ScreenNotice.DisplayState?) {
        #expect(ScreenNotice.current(isLocked: true, capturedDisplay: display) == .locked)
    }

    @Test("an unlocked Mac reports the captured display's state")
    func displayStates() {
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .offline) == .displayDisconnected)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .online(awake: false)) == .asleep)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .online(awake: true)) == nil)
    }

    @Test("with no display captured there is nothing to say about one")
    func windowCapture() {
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: nil) == nil)
    }

    @Test("each notice round-trips through its code", arguments: ScreenNotice.allCases)
    func codeRoundTrip(_ notice: ScreenNotice) {
        #expect(ScreenNotice(code: notice.code) == notice)
    }

    @Test("a code that is not about the screen is not a screen notice")
    func otherCodes() {
        let screenCodes = Set(ScreenNotice.allCases.map(\.code))
        for code in NoticeCode.allCases where !screenCodes.contains(code) {
            #expect(ScreenNotice(code: code) == nil)
        }
    }

    /// Phones from before notice codes match the English, so these strings are part of the wire.
    @Test("the wire text is what older phones match")
    func wireTextIsFixed() {
        #expect(ScreenNotice.locked.wireMessage == "This Mac is locked.")
        #expect(ScreenNotice.displayDisconnected.wireMessage == "That display is no longer connected. Choose another from Sources.")
        #expect(ScreenNotice.asleep.wireMessage == "This Mac's screen is asleep.")
    }

    @Test("only a lock carries the display to unlock")
    func lockedDisplayOnlyOnLock() {
        #expect(ScreenNotice.locked.payload(lockedDisplayID: 7).lockedDisplayID == 7)
        #expect(ScreenNotice.asleep.payload(lockedDisplayID: 7).lockedDisplayID == nil)
        #expect(ScreenNotice.displayDisconnected.payload(lockedDisplayID: 7).lockedDisplayID == nil)
    }

    @Test("the payload carries the code, text and symbol", arguments: ScreenNotice.allCases)
    func payloadFields(_ notice: ScreenNotice) {
        let payload = notice.payload(lockedDisplayID: nil)
        #expect(payload.knownCode == notice.code)
        #expect(payload.message == notice.wireMessage)
        #expect(payload.symbol == notice.symbol)
    }
}
