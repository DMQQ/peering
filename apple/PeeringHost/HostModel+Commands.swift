import AppKit
import Foundation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// Where a command goes once its session and its server have taken what is theirs.
extension HostModel {
    /// Hands a command to the part of the host that answers it. `generation` is the server whose session sent it.
    nonisolated static func dispatch(
        _ command: RemoteCommand, to model: HostModel?, of generation: Listening.Generation,
        coordinator: VideoCoordinator, inputGate: OffDesktopInputGate
    ) {
        noteReceived(command)
        switch HostCommandRoute(command) {
        case .capture(let own):
            answer(own, with: coordinator)
        case .model(let own):
            answer(own, on: model, of: generation, said: DiagnosticCommandText.shownChange(command) ?? DiagnosticCommandText.kind(of: command))
        case .input(let input):
            // A mosaic takes no input (a point's meaning depends on the tile); a backstop against a stale single-source transform.
            if coordinator.isShowingMosaic { return noteDroppedForMosaic(input) }
            inputGate.pass(input, source: coordinator.liveSource)
        case .session, .hostSettings:
            hostLog.debug("dropped a command that its session or its server answers and that reached the model's routing")
        }
    }

    /// Straight through, off the main actor: these concern the capture's own queues.
    private nonisolated static func answer(_ command: HostCommandRoute.CaptureCommand, with coordinator: VideoCoordinator) {
        switch command {
        case .setStreamQuality(let fps, let bitrateKbps):
            coordinator.setStreamQuality(fps: fps, bitrateKbps: bitrateKbps)
        case .refreshSpacePreviews:
            coordinator.refreshSpacePreviews()
        case .requestKeyframe:
            coordinator.requestKeyframe()
        case .setParityGroup(let group):
            coordinator.setParityGroup(group)
        case .setAudioEnabled(let enabled):
            coordinator.setAudioEnabled(enabled)
        case .refreshSourceThumbnails:
            coordinator.refreshSourceThumbnails()
        case .watchSourceThumbnails(let watching):
            coordinator.watchSourceThumbnails(watching)
        }
    }

    /// The hop to the main actor every command the model answers takes. One from a server since stopped or replaced is dropped there: privacy mode or a new display would be turned on with no ending left to undo it.
    /// - Parameter said: the command in words, for the line that says it was dropped.
    private nonisolated static func answer(
        _ command: HostCommandRoute.ModelCommand, on model: HostModel?, of generation: Listening.Generation, said: String
    ) {
        Task { @MainActor [weak model] in
            guard let model, model.isCurrentServer(generation) else {
                hostLog.notice("dropped a command from a server no longer listening: \(said, privacy: .public)")
                return
            }
            await model.answer(command)
        }
    }

    /// A command that changes what is shown, in the words the phone logs when it sends it, so the two logs can be matched; any other by its kind alone, never by what it carries. Pointer moves and keys are not logged at all.
    private nonisolated static func noteReceived(_ command: RemoteCommand) {
        if let change = DiagnosticCommandText.shownChange(command) {
            hostLog.info("command received: \(change, privacy: .public)")
        } else if !command.isUserInput {
            hostLog.debug("command received: \(DiagnosticCommandText.kind(of: command), privacy: .public)")
        }
    }

    /// Input arriving while a mosaic is shown is dropped on purpose and comes sixty times a second, so it is counted and said once at the start and then once every ten seconds.
    private nonisolated static let mosaicDrops = OSAllocatedUnfairLock(initialState: LogTally(every: .seconds(10)))

    private nonisolated static func noteDroppedForMosaic(_ input: InputCommand) {
        guard let counted = mosaicDrops.withLock({ $0.note("\(input.kind)") }) else { return }
        hostLog.notice("input dropped, a mosaic is on screen: \(counted, privacy: .public)")
    }

    private func answer(_ command: HostCommandRoute.ModelCommand) async {
        switch command {
        case .setCaptureSource(let source):
            applyCaptureSource(source)
        case .launchApplication(let bundleIdentifier):
            launchApplication(bundleIdentifier: bundleIdentifier)
        case .reportDeviceOrientation(let isLandscape):
            virtualDisplays.deviceTurned(landscape: isLandscape)
        case .setPrivacyMode(let enabled):
            privacyMode.set(enabled)
        case .lockScreen:
            Self.postLockScreenShortcut()
        case .addVirtualDisplay(let name, let width, let height, let startLandscape):
            virtualDisplays.add(name: name, width: width, height: height, startLandscape: startLandscape)
        case .removeVirtualDisplay(let displayID):
            await virtualDisplays.remove(displayID: displayID)
        case .renameVirtualDisplay(let displayID, let name):
            virtualDisplays.rename(displayID: displayID, name: name)
        case .performWindowAction(let windowID, let action):
            performWindowAction(action, windowID: windowID)
        case .openNewWindow(let bundleIdentifier):
            openNewWindow(bundleIdentifier: bundleIdentifier)
        case .quitApplication(let bundleIdentifier):
            forceQuitApplication(bundleIdentifier: bundleIdentifier)
        case .raiseApplication(let bundleIdentifier, let windowID):
            raiseApplication(bundleIdentifier: bundleIdentifier, windowID: windowID)
        case .switchToSpace(let display, let index):
            await showSpace(index, on: display)
        case .switchSpace(let direction):
            await coordinator?.photographDepartingSpace(on: nil)
            _ = switchSpaceRelative(direction: direction)
        }
    }

    private func showSpace(_ index: Int, on display: UInt32) async {
        await coordinator?.photographDepartingSpace(on: display)
        // switchToSpace returns whether the window server accepted the move; whether the picture followed arrives later, see report(spaceSwitchRoute:index:display:).
        _ = switchToSpace(display: display, index: index) { [self] route in
            Task { @MainActor in
                report(spaceSwitchRoute: route, index: index, display: display)
            }
        }
    }

    @MainActor
    private static func postLockScreenShortcut() {
        let source = CGEventSource(stateID: .hidSystemState)
        // Keycode 12 is `Q`. 0x19 is `L`, which is silently not the lock shortcut.
        let down = CGEvent(keyboardEventSource: source, virtualKey: 12, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: 12, keyDown: false)
        down?.flags = [.maskCommand, .maskControl]
        up?.flags = [.maskCommand, .maskControl]
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
        hostLog.notice("lock screen shortcut posted")
    }
}
