import Foundation
import RemoteCore

/// One of every command, so a rule about every command is checked against all of them.
enum RemoteCommandSamples {
    enum Name: CaseIterable, Sendable {
        case mouseMove, mouseDown, mouseUp, scroll, keyDown, keyUp, textInput, switchSpace, switchToSpace, joystickMove
        case setCaptureSource, launchApplication, setStreamQuality, setVideoEnabled, refreshSpacePreviews, requestKeyframe
        case setParityGroup, setAudioEnabled, refreshSourceThumbnails, watchSourceThumbnails, setPrivacyMode, lockScreen
        case requestClipboard, pushClipboard, pushClipboardImage, reportDeviceOrientation
        case addVirtualDisplay, removeVirtualDisplay, renameVirtualDisplay
        case performWindowAction, openNewWindow, quitApplication, raiseApplication, setHostSettings
    }

    static let all: [RemoteCommand] = [
        .mouseMove(to: NormalizedPoint(x: 0.25, y: 0.75)),
        .mouseDown(button: .left),
        .mouseUp(button: .left),
        .scroll(dx: 1, dy: -2),
        .keyDown(keyCode: 12, modifiers: [.command]),
        .keyUp(keyCode: 12, modifiers: [.command]),
        .textInput("a"),
        .switchSpace(direction: .right),
        .switchToSpace(display: 3, index: 2),
        .joystickMove(dx: 4, dy: 5),
        .setCaptureSource(.window(9)),
        .launchApplication(bundleIdentifier: "com.example.editor"),
        .setStreamQuality(fps: 30, bitrateKbps: 8000),
        .setVideoEnabled(false),
        .refreshSpacePreviews,
        .requestKeyframe,
        .setParityGroup(6),
        .setAudioEnabled(true),
        .refreshSourceThumbnails,
        .watchSourceThumbnails(true),
        .setPrivacyMode(enabled: true),
        .lockScreen,
        .requestClipboard,
        .pushClipboard(text: "copied"),
        .pushClipboardImage(png: Data([1, 2, 3])),
        .reportDeviceOrientation(isLandscape: true),
        .addVirtualDisplay(name: "Side", width: 1170, height: 2532, startLandscape: true),
        .removeVirtualDisplay(displayID: 7),
        .renameVirtualDisplay(displayID: 7, name: "Desk"),
        .performWindowAction(windowID: 11, action: .minimize),
        .openNewWindow(bundleIdentifier: "com.example.editor"),
        .quitApplication(bundleIdentifier: "com.example.editor"),
        .raiseApplication(bundleIdentifier: "com.example.editor", windowID: 11),
        .setHostSettings(HostSettings(keepMacAwake: true)),
    ]

    /// No `default`: a command added to the wire does not compile here until it has a name, and then ``all`` fails its test until it has a sample.
    static func name(of command: RemoteCommand) -> Name {
        switch command {
        case .mouseMove: .mouseMove
        case .mouseDown: .mouseDown
        case .mouseUp: .mouseUp
        case .scroll: .scroll
        case .keyDown: .keyDown
        case .keyUp: .keyUp
        case .textInput: .textInput
        case .switchSpace: .switchSpace
        case .switchToSpace: .switchToSpace
        case .joystickMove: .joystickMove
        case .setCaptureSource: .setCaptureSource
        case .launchApplication: .launchApplication
        case .setStreamQuality: .setStreamQuality
        case .setVideoEnabled: .setVideoEnabled
        case .refreshSpacePreviews: .refreshSpacePreviews
        case .requestKeyframe: .requestKeyframe
        case .setParityGroup: .setParityGroup
        case .setAudioEnabled: .setAudioEnabled
        case .refreshSourceThumbnails: .refreshSourceThumbnails
        case .watchSourceThumbnails: .watchSourceThumbnails
        case .setPrivacyMode: .setPrivacyMode
        case .lockScreen: .lockScreen
        case .requestClipboard: .requestClipboard
        case .pushClipboard: .pushClipboard
        case .pushClipboardImage: .pushClipboardImage
        case .reportDeviceOrientation: .reportDeviceOrientation
        case .addVirtualDisplay: .addVirtualDisplay
        case .removeVirtualDisplay: .removeVirtualDisplay
        case .renameVirtualDisplay: .renameVirtualDisplay
        case .performWindowAction: .performWindowAction
        case .openNewWindow: .openNewWindow
        case .quitApplication: .quitApplication
        case .raiseApplication: .raiseApplication
        case .setHostSettings: .setHostSettings
        }
    }

    static func names(where holds: (RemoteCommand) -> Bool) -> Set<Name> {
        Set(all.filter(holds).map(name(of:)))
    }
}
