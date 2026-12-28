import Foundation
import PeeringKit
import RemoteCore

extension HostModel {
    func wireInput(of server: HostServer, to coordinator: VideoCoordinator, generation: Listening.Generation) {
        // Captured directly, not through self: hopping to the main actor would put every pointer event behind SwiftUI.
        let input = self.input
        let textFocusWatcher = self.textFocusWatcher
        let raise: @MainActor @Sendable (CaptureSource) async -> Void = { [weak self] source in
            guard let self, self.isCurrentServer(generation) else { return }
            await self.raiseSource(for: source)
        }
        let deliver: @Sendable (InputCommand) -> Void = { delivered in
            input.perform(delivered)
            switch delivered.event {
            case .buttonUp(.left): textFocusWatcher.clicked(at: input.cursor)
            case .text, .keyUp: textFocusWatcher.typed()
            case .pointerMove, .joystickMove, .buttonDown, .buttonUp, .scroll, .keyDown: break
            }
        }
        let gate = OffDesktopInputGate(queue: input.queue, raise: raise, deliver: deliver)
        offDesktopGate = gate
        let handle: @Sendable (RemoteCommand, DuplicateInputFilter.Source) -> Void = { [weak self] command, path in
            // On the queue the command arrived on, before the switch hops to the main actor. See ``VideoCoordinator/sourceAsked(_:)``.
            if case .setCaptureSource(let source) = command { coordinator.sourceAsked(source) }
            Self.dispatch(command, to: self, of: generation, coordinator: coordinator) { input in
                gate.receive(input, from: path, showing: coordinator.liveSource)
            }
        }
        server.callbacks.onCommand = { command in handle(command, .control) }
        coordinator.setDirectInput { command in handle(command, .direct) }
    }
}
