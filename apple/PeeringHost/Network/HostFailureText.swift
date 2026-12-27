import Foundation

enum HostFailureText {
    /// Our own errors word themselves in the Mac's language; anything else is shown as it was written.
    static func resource(for error: any Error) -> LocalizedStringResource {
        switch error {
        case let error as HostSession.SessionError: error.message
        case let error as HostServer.Failure: error.message
        case let error as VirtualDisplay.Failure: error.message
        default: "\((error as? LocalizedError)?.errorDescription ?? "\(error)")"
        }
    }
}

extension HostEvent {
    static func failed(because error: any Error) -> HostEvent {
        .failed(HostFailureText.resource(for: error))
    }
}
