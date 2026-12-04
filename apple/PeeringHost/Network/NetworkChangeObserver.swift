import AppKit
import PeeringKit
import Network
import os

private let observerLog = Logger(subsystem: "pl.dmq.peering.host", category: "network")

/// Calls back when this Mac wakes or its network path changes, the two moments a signalling socket is most likely to be half open.
final class NetworkChangeObserver: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "pl.dmq.peering.host.path-monitor")
    private var wakeToken: (any NSObjectProtocol)?
    private let lock = NSLock()
    private var change = NetworkPathChange()

    init(onChange: @escaping @Sendable () -> Void) {
        wakeToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: nil
        ) { _ in
            observerLog.notice("this Mac woke from sleep")
            onChange()
        }

        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let changed = lock.withLock {
                change.update(isSatisfied: path.status == .satisfied, interfaceNames: path.availableInterfaces.map(\.name))
            }
            if changed {
                let interfaces = path.availableInterfaces.map(\.name).joined(separator: ",")
                observerLog.notice("network path changed: \(path.status == .satisfied ? "online" : "offline", privacy: .public) · interfaces \(interfaces, privacy: .public) · expensive \(path.isExpensive, privacy: .public)")
                onChange()
            }
        }
        monitor.start(queue: monitorQueue)
    }

    func cancel() {
        monitor.cancel()
        if let wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(wakeToken) }
        wakeToken = nil
    }
}
