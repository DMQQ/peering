import Foundation
import PeeringKit
import RemoteCore

extension HostTelemetry {
    /// A phone whose hello names a client that is already open replaces it: the older session is closed here, as `replaced`.
    static func sessionOpened(clientID: String, sessionRef: String?, clientPlatform: String?, viaRelay: Bool) {
        let previous = HostSessionFacts.shared.opened(clientID: clientID, sessionRef: sessionRef, clientPlatform: clientPlatform, viaRelay: viaRelay)
        guard let previous else { return }
        sendEnd(previous, reason: .replaced, bytesSent: 0, droppedFrames: 0, restarts: 0, directPathKind: nil, directPath: nil)
    }

    static func sessionStarted(clientID: String, droppedFrames: Int) {
        HostSessionFacts.shared.baseline(clientID: clientID, droppedFrames: droppedFrames)
        var properties: [String: Any] = [:]
        if let facts = HostSessionFacts.shared.peek(clientID: clientID) {
            properties["route"] = facts.viaRelay ? HostEventCodes.Route.relay.rawValue : HostEventCodes.Route.lan.rawValue
            properties["client_platform"] = HostEventCodes.clientPlatformName(facts.clientPlatform)
            if let ref = facts.sessionRef { properties["session_ref"] = ref }
        }
        Analytics.send("host_session_started", properties)
    }

    /// The first reason noted for the client wins; without one the phone closed it.
    static func sessionEnded(
        clientID: String, bytesSent: Int64, droppedFrames: Int, directPathKind: PathKind?, directPath: HostEventCodes.DirectPathFacts?
    ) {
        guard let closed = HostSessionFacts.shared.closed(clientID: clientID) else {
            Analytics.send("host_session_ended", [:])
            return
        }
        let reason = closed.entry.endReason ?? .clientClosed
        sendEnd(
            closed.entry, reason: reason, bytesSent: bytesSent, droppedFrames: max(0, droppedFrames - closed.entry.droppedAtStart),
            restarts: closed.encoderRestarts, directPathKind: directPathKind, directPath: directPath
        )
    }

    private static func sendEnd(
        _ entry: HostSessionFacts.Entry, reason: HostEventCodes.EndReason, bytesSent: Int64, droppedFrames: Int, restarts: Int,
        directPathKind: PathKind?, directPath: HostEventCodes.DirectPathFacts?
    ) {
        let route = HostEventCodes.Route(.picture(viaRelay: entry.viaRelay, direct: directPathKind))
        let properties = HostEventCodes.endProperties(
            reason: reason, durationSeconds: Int(Date().timeIntervalSince(entry.started)), route: route,
            clientPlatform: entry.clientPlatform, bytesSent: bytesSent, droppedFrames: droppedFrames,
            encoderRestarts: restarts, sessionRef: entry.sessionRef, directPath: directPath,
            nat: NATMappingCache.shared.latest
        )
        Analytics.send("host_session_ended", properties)
    }
}
