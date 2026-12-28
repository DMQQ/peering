import RemoteCore
import Testing

@testable import PeeringKit

struct InputGateVerdictTests {
    private typealias Kind = InputCommand.Kind

    /// What the Mac is like when a command arrives, and a count of what the verdict asked about it.
    private final class Mac {
        var windowsOnScreen: Set<UInt32> = []
        var sourcesBehindAnotherApp: [CaptureSource] = []
        var dialog: TouchIDDialog?
        private(set) var asked: [String] = []

        func verdict(for kind: Kind, from source: CaptureSource?) -> InputGateVerdict {
            InputGateVerdict(
                for: kind, from: source,
                windowIsOnScreen: { id in
                    self.asked.append("on screen")
                    return self.windowsOnScreen.contains(id)
                },
                isBehindAnotherApp: { source in
                    self.asked.append("behind")
                    return self.sourcesBehindAnotherApp.contains(source)
                },
                unadvancedTouchIDDialog: {
                    self.asked.append("dialog")
                    return self.dialog
                }
            )
        }
    }

    private static let window = CaptureSource.window(7)
    private static let dialog = TouchIDDialog(processID: 900, windowID: 41)
    private static let everySource: [CaptureSource?] = [nil, .display(1), .application(55), window]

    /// The pointer path: sixty of these a second, so the verdict looks at nothing on the Mac for them.
    @Test func whatStartsNoInteractionPassesWithoutAskingTheMacAnything() {
        let mac = Mac()
        mac.sourcesBehindAnotherApp = [Self.window, .application(55)]
        mac.dialog = Self.dialog
        for kind in Kind.allCases where !kind.startsInteraction {
            for source in Self.everySource {
                #expect(mac.verdict(for: kind, from: source) == .pass)
            }
        }
        #expect(mac.asked.isEmpty)
    }

    @Test func anInteractionWithAWindowOnAnotherDesktopIsHeldUntilTheMacIsThere() {
        let mac = Mac()
        for kind in Kind.allCases where kind.startsInteraction {
            #expect(mac.verdict(for: kind, from: Self.window) == .holdUntilOnDesktop(windowID: 7))
        }
    }

    /// The desktop first: raising an app or pressing a dialog's button means nothing before the Mac shows the window.
    @Test func theDesktopIsDecidedBeforeTheAppInFrontAndTheDialog() {
        let mac = Mac()
        mac.sourcesBehindAnotherApp = [Self.window]
        mac.dialog = Self.dialog
        #expect(mac.verdict(for: .keyDown, from: Self.window) == .holdUntilOnDesktop(windowID: 7))
        #expect(mac.asked == ["on screen"])
    }

    @Test func aPressOrTypingForAnAppBehindAnotherIsHeldWhileItIsRaised() {
        let mac = Mac()
        mac.windowsOnScreen = [7]
        mac.sourcesBehindAnotherApp = [Self.window, .application(55)]
        for kind in Kind.allCases where kind.needsFocus {
            #expect(mac.verdict(for: kind, from: Self.window) == .holdWhileRaising(Self.window))
            #expect(mac.verdict(for: kind, from: .application(55)) == .holdWhileRaising(.application(55)))
        }
    }

    /// A scroll goes to whatever is under the pointer, wherever the keyboard is.
    @Test func aScrollIsNotHeldForTheAppInFrontAndDoesNotAskWhichItIs() {
        let mac = Mac()
        mac.windowsOnScreen = [7]
        mac.sourcesBehindAnotherApp = [Self.window]
        mac.dialog = Self.dialog
        #expect(mac.verdict(for: .scroll, from: Self.window) == .pass)
        #expect(mac.asked == ["on screen"])
    }

    @Test func onlyAWindowIsAskedWhetherItIsOnScreen() {
        let mac = Mac()
        _ = mac.verdict(for: .buttonDown, from: .display(1))
        _ = mac.verdict(for: .buttonDown, from: .application(55))
        _ = mac.verdict(for: .buttonDown, from: nil)
        #expect(!mac.asked.contains("on screen"))
    }

    @Test func typingWithTheTouchIDDialogUpIsHeldForItsPasswordField() {
        let mac = Mac()
        mac.windowsOnScreen = [7]
        mac.dialog = Self.dialog
        for kind in Kind.allCases where kind.isTyping {
            for source in Self.everySource {
                #expect(mac.verdict(for: kind, from: source) == .holdForTouchIDDialog(Self.dialog))
            }
        }
    }

    @Test func aPressIsNotHeldForTheDialogAndDoesNotAskAboutIt() {
        let mac = Mac()
        mac.dialog = Self.dialog
        #expect(mac.verdict(for: .buttonDown, from: .display(1)) == .pass)
        #expect(!mac.asked.contains("dialog"))
    }

    @Test func typingWithNothingInTheWayPasses() {
        let mac = Mac()
        mac.windowsOnScreen = [7]
        for source in Self.everySource {
            #expect(mac.verdict(for: .keyDown, from: source) == .pass)
            #expect(mac.verdict(for: .text, from: source) == .pass)
        }
    }

    /// Raising comes before the dialog: a key can wait for only one of them, and the next one asks again.
    @Test func anAppBehindAnotherIsRaisedBeforeTheDialogIsLookedAt() {
        let mac = Mac()
        mac.sourcesBehindAnotherApp = [.application(55)]
        mac.dialog = Self.dialog
        #expect(mac.verdict(for: .text, from: .application(55)) == .holdWhileRaising(.application(55)))
        #expect(mac.asked == ["behind"])
    }
}
