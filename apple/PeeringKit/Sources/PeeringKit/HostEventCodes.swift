import Foundation
import RemoteCore

/// The closed sets and buckets the Mac host's session and error events draw from.
public enum HostEventCodes {
    public enum EndReason: String, Sendable, CaseIterable {
        case clientClosed, silence, backgroundedSilence, forgotten, hostStopped, error, replaced
    }

    public enum Route: String, Sendable, CaseIterable {
        case lan, relay, direct, tailnet

        public init(_ path: PathKind) {
            switch path {
            case .lan: self = .lan
            case .relay: self = .relay
            case .tailnet: self = .tailnet
            case .ipv6, .forward, .punched: self = .direct
            }
        }
    }

    public enum ErrorCode: String, Sendable, CaseIterable {
        case captureFailed, captureStopped, permissionRevoked, encoderFailed, relayDisconnected, relayRegistrationFailed
        case virtualDisplayFailed, agentCrashed, fileTransferFailed, pairingRefused, hookInstallFailed
        case relayUDPBlocked, relayPhoneNeverArrived
    }

    /// Where an error happened, in the words `docs/analytics-events.md` lists for the `stage` property.
    public enum ErrorStage: String, Sendable, CaseIterable {
        case capture, stream, encode, recovery, start, register, connection, confirm, proof, approval, save
        case display, agent, fileTransfer, permission
    }

    /// `nil` is a phone from before the field, which is an iPhone build.
    public static func clientPlatformName(_ platform: String?) -> String {
        switch platform {
        case nil, "ios": "ios"
        case "android": "android"
        default: "unknown"
        }
    }

    public static func encoderRestarts(_ count: Int) -> Int {
        min(max(count, 0), 20)
    }

    /// What the Mac's own attempt at a path straight to the phone came to, and what its router said about forwarding a port.
    public struct DirectPathFacts: Sendable, Equatable {
        public var outcome: ClientSession.DirectPath
        public var portMapping: PortMappingResult

        public init(outcome: ClientSession.DirectPath, portMapping: PortMappingResult) {
            self.outcome = outcome
            self.portMapping = portMapping
        }
    }

    public static func endProperties(
        reason: EndReason, durationSeconds: Int, route: Route, clientPlatform: String?,
        bytesSent: Int64, droppedFrames: Int, encoderRestarts: Int, sessionRef: String?,
        directPath: DirectPathFacts? = nil, nat: NATMapping? = nil
    ) -> [String: any Sendable] {
        var properties: [String: any Sendable] = [
            "end_reason": reason.rawValue,
            "duration_s": max(durationSeconds, 0),
            "route": route.rawValue,
            "client_platform": clientPlatformName(clientPlatform),
            "bytes_sent_bucket": ConnectionBuckets.bytes(bytesSent),
            "dropped_frames_bucket": ConnectionBuckets.droppedFrames(droppedFrames),
            "encoder_restarts": Self.encoderRestarts(encoderRestarts),
        ]
        if let sessionRef = SessionRef.sanitized(sessionRef) { properties["session_ref"] = sessionRef }
        if route != .lan, let directPath {
            properties["direct_outcome"] = directPath.outcome.outcomeName
            properties["port_mapping"] = directPath.portMapping.rawValue
            if let family = directPath.outcome.peerFamily { properties["direct_peer_family"] = family }
        }
        if route != .lan, let nat { properties.merge(nat.analyticsProperties) { _, new in new } }
        return properties
    }
}
