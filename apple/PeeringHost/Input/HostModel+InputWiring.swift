import Foundation
import PeeringKit
import RemoteCore

extension HostModel {
    func wireInput(of server: HostServer, to coordinator: VideoCoordinator, generation: Listening.Generation) {
        // Captured directly, not through self: hopping to the main actor would put every pointer event behind SwiftUI.
        let input = self.input
        let textFocusWatcher = self.textFocusWatcher
        let raise: @MainActor @Sendable (CaptureSource) -> Void = { [weak self] source in
            guard let self, self.isCurrentServer(generation) else { return }
            self.raiseSource(for: source)
        }
        let deliver: @Sendable (RemoteCommand) -> Void = { command in
            input.perform(command)
            switch command {
            case .mouseUp(.left): textFocusWatcher.clicked(at: input.clickLocation)
            case .textInput, .keyUp: textFocusWatcher.typed()
            default: break
            }
        }
        let offDesktopGate = OffDesktopInputGate(raise: raise, deliver: deliver, releaseLeftHeld: { input.releaseAll() })
        self.offDesktopGate = offDesktopGate
        let handle: @Sendable (RemoteCommand) -> Void = { [weak self] command in
            if Self.dispatch(command, to: self, of: generation, coordinator: coordinator) { return }
            // A mosaic takes no input (a point's meaning depends on the tile); a backstop against a stale single-source transform.
            if command.isUserInput, coordinator.isShowingMosaic { return }
            offDesktopGate.pass(command, source: coordinator.liveSource)
        }
        // A click or key reaches the Mac on both paths; the gate lets the first copy through.
        let gate = DuplicateInputGate()
        server.callbacks.onCommand = { command in
            if gate.shouldApply(command, from: .control) { handle(command) }
        }
        coordinator.lock.withLock {
            coordinator.directInput = { command in
                if gate.shouldApply(command, from: .direct) { handle(command) }
            }
        }
    }
}
