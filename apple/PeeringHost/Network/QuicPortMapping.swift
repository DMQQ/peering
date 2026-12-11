import Foundation
import PeeringKit
import RemoteCore

/// The router's forward to the QUIC listener's port, asked for over UPnP, NAT-PMP or PCP: a public address the phone can reach with no hole punched, which is what a phone behind a NAT that never punches needs.
///
/// `@unchecked Sendable`: `result` and `mapped` are guarded by `lock`; `mapping` is touched only by `start` and `stop`, which the server calls on its queue.
final class QuicPortMapping: @unchecked Sendable {
    private let lock = NSLock()
    private var mapping: UDPPortMapping?
    private var _result: PortMappingResult = .notAsked
    private var _mapped: String?

    /// What the router answered, for the session's end event.
    var result: PortMappingResult { lock.withLock { _result } }
    /// The public `host:port` the router forwards, when it gave a usable one.
    var mapped: String? { lock.withLock { _mapped } }

    /// `onNewAddress` runs when the address worth announcing changes, on the mapping's own queue.
    func start(port: UInt16, onNewAddress: @escaping @Sendable () -> Void) {
        let mapping = UDPPortMapping(internalPort: port) { [weak self] result, mapped in
            guard let self else { return }
            let changed = lock.withLock { () -> Bool in
                _result = result
                defer { _mapped = mapped }
                return _mapped != mapped
            }
            if changed { onNewAddress() }
        }
        self.mapping = mapping
        mapping.start()
    }

    func stop() {
        mapping?.stop()
        mapping = nil
        lock.withLock {
            _result = .notAsked
            _mapped = nil
        }
    }
}
