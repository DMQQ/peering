import Foundation
import PeeringKit

extension HostModel {
    /// What the window and the menu bar say about listening. The host's own type, so a view reading it needs nothing of the machine behind it.
    enum Status: Equatable {
        case idle
        case starting
        case listening(port: UInt16)
        case failed(LocalizedStringResource)

        var isListening: Bool {
            if case .listening = self { return true }
            return false
        }
    }

    /// Read from the listening machine and never stored, so nothing can set it apart from the server it describes.
    var status: Status {
        switch listening.shown {
        case .idle: .idle
        case .starting: .starting
        case .listening(let port): .listening(port: port)
        case .failed(let reason): .failed(reason)
        }
    }
}
