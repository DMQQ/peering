import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct HostCommandRouteTests {
    private typealias Name = RemoteCommandSamples.Name

    private func names(where holds: (HostCommandRoute) -> Bool) -> Set<Name> {
        RemoteCommandSamples.names { holds(HostCommandRoute($0)) }
    }

    @Test func theSamplesHoldOneOfEveryCommand() {
        let sampled = RemoteCommandSamples.all.map(RemoteCommandSamples.name(of:))
        #expect(Set(sampled) == Set(Name.allCases))
        #expect(sampled.count == Name.allCases.count)
    }

    // MARK: - Which layer answers

    @Test func theSessionAnswersTheClipboardAndThePictureSwitchItself() {
        let own = names { if case .session = $0 { true } else { false } }
        #expect(own == [.requestClipboard, .pushClipboard, .pushClipboardImage, .setVideoEnabled])
    }

    @Test func theServerAnswersOnlyTheHostSettings() {
        #expect(names { if case .hostSettings = $0 { true } else { false } } == [.setHostSettings])
    }

    @Test func theCaptureAnswersWhatConcernsThePictureAndItsSound() {
        let own = names { if case .capture = $0 { true } else { false } }
        #expect(own == [
            .setStreamQuality, .refreshSpacePreviews, .requestKeyframe, .setParityGroup, .setAudioEnabled,
            .refreshSourceThumbnails, .watchSourceThumbnails,
        ])
    }

    /// A desktop switch is the model's although the phone counts it as user input: injected Control and arrow keys are swallowed by the window server.
    @Test func theModelAnswersWhatChangesTheMacItself() {
        let own = names { if case .model = $0 { true } else { false } }
        #expect(own == [
            .setCaptureSource, .launchApplication, .reportDeviceOrientation, .setPrivacyMode, .lockScreen,
            .addVirtualDisplay, .removeVirtualDisplay, .renameVirtualDisplay,
            .performWindowAction, .openNewWindow, .quitApplication, .raiseApplication,
            .switchToSpace, .switchSpace,
        ])
    }

    // MARK: - Input

    /// The model drops input while a mosaic is shown without asking the command again, so the two sets have to be one.
    @Test func inputIsExactlyWhatAMosaicBlocks() {
        for command in RemoteCommandSamples.all {
            #expect(HostCommandRoute(command).isInput == command.isBlockedByMosaic, "\(RemoteCommandSamples.name(of: command))")
        }
    }

    /// A datagram reaches the model without passing its session or its server, so nothing those two answer may travel on it.
    @Test func everythingTheDatagramPathCarriesIsInput() {
        let carried = RemoteCommandSamples.all.filter(DirectCommand.isEligible)
        #expect(!carried.isEmpty)
        #expect(carried.allSatisfy { HostCommandRoute($0).isInput })
    }

    /// The releases for a client that left skip its session too.
    @Test func whatALeavingClientReleasesIsInput() {
        var ledger = HeldInputLedger()
        for command in RemoteCommandSamples.all { ledger.observe(command) }
        ledger.observe(.keyDown(keyCode: 55, modifiers: []))
        let releases = ledger.releaseCommands()
        #expect(!releases.isEmpty)
        #expect(releases.allSatisfy { HostCommandRoute($0).isInput })
    }

    @Test(arguments: [
        (RemoteCommand.mouseMove(to: NormalizedPoint(x: 0.1, y: 0.9)), InputCommand.Kind.pointerMove),
        (.joystickMove(dx: 3, dy: -4), .joystickMove),
        (.mouseDown(button: .right), .buttonDown),
        (.mouseUp(button: .right), .buttonUp),
        (.scroll(dx: 2, dy: 8), .scroll),
        (.keyDown(keyCode: 36, modifiers: [.shift]), .keyDown),
        (.keyUp(keyCode: 36, modifiers: [.shift]), .keyUp),
        (.textInput("né"), .text),
    ])
    func inputCarriesItsCommandUnchangedAndSaysWhatKindItIs(command: RemoteCommand, kind: InputCommand.Kind) {
        guard case .input(let input) = HostCommandRoute(command) else {
            Issue.record("\(command) was not routed as input")
            return
        }
        #expect(input.command == command)
        #expect(input.kind == kind)
    }

    /// The injector switches over these and nothing else, so each has to hold all that its event is posted from.
    @Test(arguments: [
        (RemoteCommand.mouseMove(to: NormalizedPoint(x: 0.1, y: 0.9)), InputCommand.Event.pointerMove(to: NormalizedPoint(x: 0.1, y: 0.9))),
        (.joystickMove(dx: 3, dy: -4), .joystickMove(dx: 3, dy: -4)),
        (.mouseDown(button: .right), .buttonDown(.right)),
        (.mouseUp(button: .left), .buttonUp(.left)),
        (.scroll(dx: 2, dy: 8), .scroll(dx: 2, dy: 8)),
        (.keyDown(keyCode: 36, modifiers: [.shift, .topRowAction]), .keyDown(keyCode: 36, modifiers: [.shift, .topRowAction])),
        (.keyUp(keyCode: 36, modifiers: .shift), .keyUp(keyCode: 36, modifiers: .shift)),
        (.textInput("né"), .text("né")),
    ])
    func inputIsHandedToTheInjectorWithWhatItPosts(command: RemoteCommand, event: InputCommand.Event) {
        #expect(HostCommandRoute(command) == .input(InputCommand(event)))
    }

    // MARK: - Queues and stopped servers

    /// Input stays off the main actor so a pointer event never waits behind SwiftUI, and the capture's commands go to its own queues.
    @Test func onlyInputTheCaptureAndThePictureSwitchStayOffTheMainActor() {
        let offMain = names { !$0.wantsMainActor }
        let input = names(where: \.isInput)
        let capture = names { if case .capture = $0 { true } else { false } }
        #expect(offMain == input.union(capture).union([.setVideoEnabled]))
    }

    /// Everything else from a session of a server since stopped is dropped: input by its gate, the model's by its hop, a clipboard push before it is written, a settings change before it is applied.
    @Test func onlyReadsAndTheStoppedServersOwnPictureOutliveIt() {
        #expect(names(where: \.outlivesItsServer) == [
            .setStreamQuality, .refreshSpacePreviews, .requestKeyframe, .setParityGroup, .setAudioEnabled,
            .refreshSourceThumbnails, .watchSourceThumbnails,
            .setVideoEnabled, .requestClipboard,
        ])
    }

    // MARK: - Payloads

    @Test(arguments: [
        (RemoteCommand.pushClipboard(text: "copied"), HostCommandRoute.session(.receiveClipboard(.text("copied")))),
        (.pushClipboardImage(png: Data([9, 8])), .session(.receiveClipboard(.image(Data([9, 8]))))),
        (.setVideoEnabled(false), .session(.setVideoEnabled(false))),
        (.setHostSettings(HostSettings(captureFrameRate: 30)), .hostSettings(HostSettings(captureFrameRate: 30))),
        (.setStreamQuality(fps: 30, bitrateKbps: 8000), .capture(.setStreamQuality(fps: 30, bitrateKbps: 8000))),
        (.setParityGroup(6), .capture(.setParityGroup(6))),
        (.setCaptureSource(.display(2)), .model(.setCaptureSource(.display(2)))),
        (
            .addVirtualDisplay(name: "Side", width: 1170, height: 2532, startLandscape: true),
            .model(.addVirtualDisplay(name: "Side", width: 1170, height: 2532, startLandscape: true))
        ),
        (.renameVirtualDisplay(displayID: 7, name: "Desk"), .model(.renameVirtualDisplay(displayID: 7, name: "Desk"))),
        (.performWindowAction(windowID: 11, action: .zoom), .model(.performWindowAction(windowID: 11, action: .zoom))),
        (
            .raiseApplication(bundleIdentifier: "com.example.editor", windowID: 11),
            .model(.raiseApplication(bundleIdentifier: "com.example.editor", windowID: 11))
        ),
        (.switchToSpace(display: 3, index: 2), .model(.switchToSpace(display: 3, index: 2))),
        (.switchSpace(direction: .left), .model(.switchSpace(direction: .left))),
    ])
    func aLayerIsHandedWhatThePhoneSent(command: RemoteCommand, route: HostCommandRoute) {
        #expect(HostCommandRoute(command) == route)
    }
}
