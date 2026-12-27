import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct DiagnosticCommandTextTests {
    @Test func aCommandThatChangesWhatIsShownIsSaidWithWhatItAsksFor() {
        #expect(DiagnosticCommandText.shownChange(.setCaptureSource(.window(412))) == "show window:412")
        #expect(DiagnosticCommandText.shownChange(.switchToSpace(display: 1, index: 3)) == "switch to space 3 on display 1")
        #expect(DiagnosticCommandText.shownChange(.switchSpace(direction: .left)) == "switch space left")
        #expect(DiagnosticCommandText.shownChange(.launchApplication(bundleIdentifier: "com.apple.Safari")) == "launch com.apple.Safari")
        #expect(DiagnosticCommandText.shownChange(.raiseApplication(bundleIdentifier: "com.apple.Safari", windowID: 9)) == "raise com.apple.Safari window 9")
        #expect(DiagnosticCommandText.shownChange(.quitApplication(bundleIdentifier: "com.apple.Safari")) == "quit com.apple.Safari")
        #expect(DiagnosticCommandText.shownChange(.performWindowAction(windowID: 9, action: .close)) == "close window 9")
        #expect(DiagnosticCommandText.shownChange(.setVideoEnabled(false)) == "picture off")
        #expect(DiagnosticCommandText.shownChange(.setPrivacyMode(enabled: true)) == "privacy mode on")
        #expect(DiagnosticCommandText.shownChange(.reportDeviceOrientation(isLandscape: true)) == "phone turned to landscape")
    }

    @Test("a virtual display is said by its size, never by the name the person gave it")
    func aVirtualDisplayIsSaidWithoutItsName() {
        let text = DiagnosticCommandText.shownChange(.addVirtualDisplay(name: "Tax return", width: 1920, height: 1080, startLandscape: true))
        #expect(text == "add a virtual display 1920x1080")
        #expect(DiagnosticCommandText.shownChange(.renameVirtualDisplay(displayID: 7, name: "Tax return")) == "rename virtual display 7")
    }

    @Test func inputAndWhatOnlyKeepsThePictureFlowingIsNotAChangeOfWhatIsShown() {
        #expect(DiagnosticCommandText.shownChange(.mouseDown(button: .left)) == nil)
        #expect(DiagnosticCommandText.shownChange(.textInput("hunter2")) == nil)
        #expect(DiagnosticCommandText.shownChange(.pushClipboard(text: "hunter2")) == nil)
        #expect(DiagnosticCommandText.shownChange(.requestKeyframe) == nil)
    }

    @Test("a command's kind is its name alone, so typed text and the clipboard never reach a log")
    func theKindOfACommandCarriesNoPayload() {
        #expect(DiagnosticCommandText.kind(of: RemoteCommand.textInput("hunter2")) == "textInput")
        #expect(DiagnosticCommandText.kind(of: RemoteCommand.pushClipboard(text: "hunter2")) == "pushClipboard")
        #expect(DiagnosticCommandText.kind(of: RemoteCommand.lockScreen) == "lockScreen")
        #expect(DiagnosticCommandText.kind(of: RemoteCommand.keyDown(keyCode: 12, modifiers: [])) == "keyDown")
    }
}
