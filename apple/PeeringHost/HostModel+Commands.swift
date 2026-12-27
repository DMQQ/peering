import AppKit
import Foundation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// Commands the host answers itself instead of injecting as input.
extension HostModel {
    /// Hands a command to the part of the host that answers it. False means it is plain input for the injector. `generation` is the server whose session sent it.
    nonisolated static func dispatch(
        _ command: RemoteCommand, to model: HostModel?, of generation: Listening.Generation, coordinator: VideoCoordinator
    ) -> Bool {
        dispatchToCoordinator(command, coordinator) || dispatchToModel(command, model, generation)
    }

    /// The hop to the main actor every command the model answers takes. One from a server since stopped or replaced is dropped there: privacy mode or a new display would be turned on with no ending left to undo it.
    private nonisolated static func onMain(
        _ model: HostModel?, _ generation: Listening.Generation, _ answer: @escaping @MainActor @Sendable (HostModel) async -> Void
    ) {
        Task { @MainActor [weak model] in
            guard let model, model.isCurrentServer(generation) else { return }
            await answer(model)
        }
    }

    /// Straight through, off the main actor: these concern the capture's own queues.
    private nonisolated static func dispatchToCoordinator(_ command: RemoteCommand, _ coordinator: VideoCoordinator) -> Bool {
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
        default:
            return false
        }
        return true
    }

    private nonisolated static func dispatchToModel(_ command: RemoteCommand, _ model: HostModel?, _ generation: Listening.Generation) -> Bool {
        switch command {
        case .setCaptureSource(let source):
            onMain(model, generation) { $0.applyCaptureSource(source) }
        case .launchApplication(let bundleIdentifier):
            onMain(model, generation) { $0.launchApplication(bundleIdentifier: bundleIdentifier) }
        case .reportDeviceOrientation(let isLandscape):
            onMain(model, generation) { $0.virtualDisplays.deviceTurned(landscape: isLandscape) }
        case .setPrivacyMode(let enabled):
            onMain(model, generation) { $0.privacyMode.set(enabled) }
        case .lockScreen:
            onMain(model, generation) { _ in Self.postLockScreenShortcut() }
        default:
            return dispatchWindowManagement(command, model, generation)
        }
        return true
    }

    private nonisolated static func dispatchWindowManagement(_ command: RemoteCommand, _ model: HostModel?, _ generation: Listening.Generation) -> Bool {
        switch command {
        case .addVirtualDisplay(let name, let width, let height, let startLandscape):
            onMain(model, generation) { $0.virtualDisplays.add(name: name, width: width, height: height, startLandscape: startLandscape) }
        case .removeVirtualDisplay(let displayID):
            onMain(model, generation) { await $0.virtualDisplays.remove(displayID: displayID) }
        case .renameVirtualDisplay(let displayID, let name):
            onMain(model, generation) { $0.virtualDisplays.rename(displayID: displayID, name: name) }
        case .performWindowAction(let windowID, let action):
            onMain(model, generation) { $0.performWindowAction(action, windowID: windowID) }
        case .openNewWindow(let bundleIdentifier):
            onMain(model, generation) { $0.openNewWindow(bundleIdentifier: bundleIdentifier) }
        case .quitApplication(let bundleIdentifier):
            onMain(model, generation) { $0.forceQuitApplication(bundleIdentifier: bundleIdentifier) }
        case .raiseApplication(let bundleIdentifier, let windowID):
            onMain(model, generation) { $0.raiseApplication(bundleIdentifier: bundleIdentifier, windowID: windowID) }
        case .switchToSpace(let display, let index):
            onMain(model, generation) { model in
                await model.coordinator?.photographDepartingSpace(on: display)
                // switchToSpace returns whether the window server accepted the move; whether the picture followed arrives later, see report(spaceSwitchRoute:index:display:).
                _ = switchToSpace(display: display, index: index) { route in
                    Task { @MainActor in
                        model.report(spaceSwitchRoute: route, index: index, display: display)
                    }
                }
            }
        case .switchSpace(let direction):
            onMain(model, generation) { model in
                await model.coordinator?.photographDepartingSpace(on: nil)
                _ = switchSpaceRelative(direction: direction)
            }
        default:
            return false
        }
        return true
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
