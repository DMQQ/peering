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

    @Test("a system prompt is said only when no display is captured")
    func promptOnlyWithoutDisplay() {
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: nil, promptOutsidePicture: true) == .promptOutsidePicture)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .online(awake: true), promptOutsidePicture: true) == nil)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: nil, promptOutsidePicture: false) == nil)
    }

    @Test("a lock and a display's state both outrank the prompt")
    func promptComesLast() {
        #expect(ScreenNotice.current(isLocked: true, capturedDisplay: nil, promptOutsidePicture: true) == .locked)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .offline, promptOutsidePicture: true) == .displayDisconnected)
        #expect(ScreenNotice.current(isLocked: false, capturedDisplay: .online(awake: false), promptOutsidePicture: true) == .asleep)
    }

    @Test("the prompt notice names its display and never a locked one")
    func promptPayload() {
        let payload = ScreenNotice.promptOutsidePicture.payload(lockedDisplayID: 7, promptDisplayID: 3)
        #expect(payload.promptDisplayID == 3)
        #expect(payload.lockedDisplayID == nil)
        #expect(payload.symbol == "key.fill")
        #expect(payload.message == "This Mac is asking for a password in a window this picture does not show. Choose the whole screen from Sources.")
        #expect(ScreenNotice.locked.payload(lockedDisplayID: 7, promptDisplayID: 3).promptDisplayID == nil)
    }

    @Test("the prompt display is left out of the wire when there is none")
    func promptDisplayOmitted() throws {
        let plain = try MessageCodec.encode(NoticePayload(message: "m"))
        #expect(!String(decoding: plain, as: UTF8.self).contains("promptDisplayID"))
        let withDisplay = try MessageCodec.encode(NoticePayload(message: "m", promptDisplayID: 2))
        #expect(try MessageCodec.decode(NoticePayload.self, from: withDisplay).promptDisplayID == 2)
    }
}
