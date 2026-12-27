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
        let deliver: @Sendable (InputCommand) -> Void = { delivered in
            input.perform(delivered)
            switch delivered.event {
            case .buttonUp(.left): textFocusWatcher.clicked(at: input.clickLocation)
            case .text, .keyUp: textFocusWatcher.typed()
            case .pointerMove, .joystickMove, .buttonDown, .buttonUp, .scroll, .keyDown: break
            }
        }
        let offDesktopGate = OffDesktopInputGate(raise: raise, deliver: deliver, releaseLeftHeld: { input.releaseAll() })
        self.offDesktopGate = offDesktopGate
        let handle: @Sendable (RemoteCommand) -> Void = { [weak self] command in
            // On the queue the command arrived on, before the switch hops to the main actor. See ``VideoCoordinator/sourceAsked(_:)``.
            if case .setCaptureSource(let source) = command { coordinator.sourceAsked(source) }
            Self.dispatch(command, to: self, of: generation, coordinator: coordinator, inputGate: offDesktopGate)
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
