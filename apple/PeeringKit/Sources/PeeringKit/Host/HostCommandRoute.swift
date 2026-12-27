import RemoteCore

/// Which part of the Mac host answers a command from the phone, with the command narrowed to what that part can be asked.
///
/// The one statement of the routing: no switch here has a `default`, so a command added to the wire does not compile until it is given a route, and each layer switches over its own narrower commands instead of naming some and dropping the rest.
public enum HostCommandRoute: Sendable, Equatable {
    /// Answered by the session that received it, on its connection's queue, and never handed on.
    case session(SessionCommand)
    /// Answered by the server, which knows whose settings they are; the change itself is made on the main actor.
    case hostSettings(HostSettings)
    /// Straight to the capture and its streams, on the queue the command arrived on.
    case capture(CaptureCommand)
    /// Answered by the model after a hop to the main actor.
    case model(ModelCommand)
    /// Posted to the Mac through the input gate, on the queue the command arrived on.
    case input(InputCommand)

    public enum SessionCommand: Sendable, Equatable {
        case requestClipboard
        case receiveClipboard(ClipboardPayload)
        case setVideoEnabled(Bool)
    }

    public enum CaptureCommand: Sendable, Equatable {
        case setStreamQuality(fps: Int, bitrateKbps: Int)
        case refreshSpacePreviews
        case requestKeyframe
        case setParityGroup(Int)
        case setAudioEnabled(Bool)
        case refreshSourceThumbnails
        case watchSourceThumbnails(Bool)
    }

    public enum ModelCommand: Sendable, Equatable {
        case setCaptureSource(CaptureSource)
        case launchApplication(bundleIdentifier: String)
        case reportDeviceOrientation(isLandscape: Bool)
        case setPrivacyMode(enabled: Bool)
        case lockScreen
        case addVirtualDisplay(name: String, width: Int, height: Int, startLandscape: Bool)
        case removeVirtualDisplay(displayID: UInt32)
        case renameVirtualDisplay(displayID: UInt32, name: String)
        case performWindowAction(windowID: UInt32, action: WindowAction)
        case openNewWindow(bundleIdentifier: String)
        case quitApplication(bundleIdentifier: String)
        case raiseApplication(bundleIdentifier: String, windowID: UInt32?)
        /// The model's, not input: injected Control and arrow keys are consumed by the window server.
        case switchToSpace(display: UInt32, index: Int)
        case switchSpace(direction: SpaceDirection)
    }

    public init(_ command: RemoteCommand) {
        switch command {
        case .mouseMove(let point): self = .input(InputCommand(.pointerMove(to: point)))
        case .joystickMove(let dx, let dy): self = .input(InputCommand(.joystickMove(dx: dx, dy: dy)))
        case .mouseDown(let button): self = .input(InputCommand(.buttonDown(button)))
        case .mouseUp(let button): self = .input(InputCommand(.buttonUp(button)))
        case .scroll(let dx, let dy): self = .input(InputCommand(.scroll(dx: dx, dy: dy)))
        case .keyDown(let keyCode, let modifiers): self = .input(InputCommand(.keyDown(keyCode: keyCode, modifiers: modifiers)))
        case .keyUp(let keyCode, let modifiers): self = .input(InputCommand(.keyUp(keyCode: keyCode, modifiers: modifiers)))
        case .textInput(let text): self = .input(InputCommand(.text(text)))
        case .requestClipboard: self = .session(.requestClipboard)
        case .pushClipboard(let text): self = .session(.receiveClipboard(.text(text)))
        case .pushClipboardImage(let png): self = .session(.receiveClipboard(.image(png)))
        case .setVideoEnabled(let enabled): self = .session(.setVideoEnabled(enabled))
        case .setHostSettings(let patch): self = .hostSettings(patch)
        case .setStreamQuality(let fps, let bitrateKbps): self = .capture(.setStreamQuality(fps: fps, bitrateKbps: bitrateKbps))
        case .refreshSpacePreviews: self = .capture(.refreshSpacePreviews)
        case .requestKeyframe: self = .capture(.requestKeyframe)
        case .setParityGroup(let group): self = .capture(.setParityGroup(group))
        case .setAudioEnabled(let enabled): self = .capture(.setAudioEnabled(enabled))
        case .refreshSourceThumbnails: self = .capture(.refreshSourceThumbnails)
        case .watchSourceThumbnails(let watching): self = .capture(.watchSourceThumbnails(watching))
        case .setCaptureSource(let source): self = .model(.setCaptureSource(source))
        case .launchApplication(let bundle): self = .model(.launchApplication(bundleIdentifier: bundle))
        case .reportDeviceOrientation(let isLandscape): self = .model(.reportDeviceOrientation(isLandscape: isLandscape))
        case .setPrivacyMode(let enabled): self = .model(.setPrivacyMode(enabled: enabled))
        case .lockScreen: self = .model(.lockScreen)
        case .addVirtualDisplay(let name, let width, let height, let startLandscape):
            self = .model(.addVirtualDisplay(name: name, width: width, height: height, startLandscape: startLandscape))
        case .removeVirtualDisplay(let displayID): self = .model(.removeVirtualDisplay(displayID: displayID))
        case .renameVirtualDisplay(let displayID, let name): self = .model(.renameVirtualDisplay(displayID: displayID, name: name))
        case .performWindowAction(let windowID, let action): self = .model(.performWindowAction(windowID: windowID, action: action))
        case .openNewWindow(let bundle): self = .model(.openNewWindow(bundleIdentifier: bundle))
        case .quitApplication(let bundle): self = .model(.quitApplication(bundleIdentifier: bundle))
        case .raiseApplication(let bundle, let windowID): self = .model(.raiseApplication(bundleIdentifier: bundle, windowID: windowID))
        case .switchToSpace(let display, let index): self = .model(.switchToSpace(display: display, index: index))
        case .switchSpace(let direction): self = .model(.switchSpace(direction: direction))
        }
    }
}

extension HostCommandRoute {
    /// Held while the input gate is shut, and refused by it for good once its server has stopped.
    public var isInput: Bool {
        switch self {
        case .input: true
        case .session, .hostSettings, .capture, .model: false
        }
    }

    /// Whether the answer is given on the main actor. Input is not: a pointer event would wait behind SwiftUI.
    public var wantsMainActor: Bool {
        switch self {
        case .hostSettings, .model: true
        case .capture, .input: false
        case .session(.requestClipboard), .session(.receiveClipboard): true
        case .session(.setVideoEnabled): false
        }
    }

    /// Whether a command from a session of a server since stopped or replaced is still carried out. What changes the Mac is not: privacy mode or a new display would be turned on with no ending left to undo it.
    public var outlivesItsServer: Bool {
        switch self {
        case .capture: true
        case .hostSettings, .model, .input: false
        case .session(.requestClipboard), .session(.setVideoEnabled): true
        case .session(.receiveClipboard): false
        }
    }
}
