import Foundation
import RemoteCore

// MARK: - Port and menu bar state

extension HostModel {
    /// Computed here rather than in the label view: an `@Observable` read inside the status item's
    /// hosted label is what invalidates it.
    var menuBarState: HostMenuBarState {
        guard permissions.allRequiredGranted else { return .setupRequired }
        guard status.isListening else { return .stopped }
        if !connectedClients.isEmpty { return .streaming }
        return pairedClientIDs.isEmpty ? .waiting : .ready
    }

    var boundPort: UInt16 {
        if case .listening(let bound) = status { return bound }
        return port
    }
}
