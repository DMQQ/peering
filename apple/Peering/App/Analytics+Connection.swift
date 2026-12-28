import Foundation
import PeeringKit
import RemoteCore
import UIKit

/// The connection events. Every value is a closed set, a bucket or a number (see ``ConnectionTelemetry``): never a Mac's name, an address, a port or an id.
extension Analytics {
    static func sessionStarted(path: String, plan: RelayPlan?, millisecondsToReady: Int?, telemetry: [String: any Sendable]) {
        setSessionContext(path: path, plan: plan?.rawValue)
        var properties: [String: Any] = ["path": path, "plan": plan?.rawValue ?? "unknown"]
        properties.merge(telemetry) { _, new in new }
        if let millisecondsToReady { properties["ms_to_ready"] = millisecondsToReady }
        send("session_started", properties)
    }

    /// What the attempt at a path straight to the Mac came to, once per session. `interface` is the phone's own network (wifi, cellular, wired): a punch that fails on one and works on another points at a carrier or a router and not at the code.
    static func directPathResolved(outcome: ClientSession.DirectPath, interface: String, path: String, sessionRef: String) {
        var properties: [String: Any] = ["outcome": outcome.outcomeName, "interface": interface, "path": path, "session_ref": sessionRef]
        if let family = outcome.peerFamily { properties["peer_family"] = family }
        if let nat = NATMappingCache.shared.latest { properties.merge(nat.analyticsProperties) { _, new in new } }
        send("direct_path_resolved", properties)
    }

    /// One move of a LAN session onto the relay: what set it off, whether the Mac followed, and how long it took. `interface` is the phone's network after the move.
    static func networkHandover(_ report: HandoverReport, interface: String, sessionRef: String) {
        var properties: [String: Any] = [
            "trigger": report.trigger.rawValue,
            "outcome": report.outcome.rawValue,
            "prepared_route": report.usedPreparedRoute,
            "ms": report.milliseconds,
            "interface": interface,
            "session_ref": sessionRef,
        ]
        if let domain = report.errorDomain, let code = report.errorCode {
            properties["error_domain"] = domain
            properties["error_code"] = code
            failed(NSError(domain: domain, code: code), in: .connection, context: ["step": "relay_route_for_handover"])
        }
        send("network_handover", properties)
    }

    /// quiche would not validate a path the Mac had answered on. `spare_ids` near zero means the connection ran out of the Mac's ids.
    static func directProbeRefused(spareIDs: Int, interface: String, sessionRef: String) {
        send("direct_probe_refused", ["spare_ids": spareIDs, "interface": interface, "session_ref": sessionRef])
    }

    /// A ready session that dropped and came back on its own: the time the person spent looking at Reconnecting.
    static func sessionRecovered(millisecondsToReady: Int, path: String, reconnectAttempt: Int, sessionRef: String) {
        send("session_recovered", ["ms_to_ready": millisecondsToReady, "path": path, "reconnect_attempt": reconnectAttempt, "session_ref": sessionRef])
    }

    /// `first_picture_ms` is absent when no picture ever arrived, which on a relayed session is how a network blocking video shows up. `end_reason` and the tallies come from ``ConnectionTelemetry/endProperties(reason:durationSeconds:reconnects:videoBytes:droppedFrames:)``.
    static func sessionEnded(path: String, video: VideoDeliveryRecord?, telemetry: [String: any Sendable]) {
        clearSessionPath()
        var properties: [String: Any] = ["path": path]
        properties.merge(videoProperties(video)) { _, new in new }
        properties.merge(telemetry) { _, new in new }
        send("session_ended", properties)
    }

    /// `video_recorded` is false when the session had no wire to ask, which is not the same as a wire that never delivered a picture.
    static func videoProperties(_ video: VideoDeliveryRecord?) -> [String: Any] {
        guard let video else { return ["video_recorded": false] }
        var properties: [String: Any] = [
            "video_recorded": true,
            // Constant since the picture has one way to arrive; still sent so the event keeps its shape.
            "video_transport": VideoTransport.primary.rawValue,
            "fell_back": false,
            "description_reasked": video.descriptionAsks,
        ]
        if let milliseconds = video.firstPictureMilliseconds { properties["first_picture_ms"] = milliseconds }
        return properties
    }

    /// `afterReady` tells a drop mid-session from a connection that never came up, and `video` is what the dropped session's picture went through, since a drop is how a network that blocks video usually ends. `appState` and `pictureInPictureActive` tell a drop the network caused from one iOS caused by freezing the app. `consecutiveDrops` is the run of silent drops the retry cap counts.
    static func connectFailed(
        afterReady: Bool, reason: String, path: String, reconnectAttempt: Int,
        secondsIntoSession: Int?, appState: String, pictureInPictureActive: Bool, video: VideoDeliveryRecord?,
        consecutiveDrops: Int, telemetry: [String: any Sendable]
    ) {
        var properties: [String: Any] = [
            "after_ready": String(afterReady), "reason": reason, "path": path,
            "reconnect_attempt": String(reconnectAttempt), "app_state": appState,
            "pip_active": String(pictureInPictureActive), "consecutive_drops": consecutiveDrops,
        ]
        if let secondsIntoSession { properties["seconds_into_session"] = String(secondsIntoSession) }
        properties.merge(videoProperties(video)) { _, new in new }
        properties.merge(telemetry) { _, new in new }
        send("connect_failed", properties)
    }

    static func name(of state: UIApplication.State) -> String {
        switch state {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }
}
