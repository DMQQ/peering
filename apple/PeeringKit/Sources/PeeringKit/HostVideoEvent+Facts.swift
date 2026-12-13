import Foundation
import RemoteCore

/// The closed sets and fact groups ``HostVideoEvent`` cases carry. Never a window title, an application name, an identifier or an address.
extension HostVideoEvent {
    public enum SourceKind: String, Sendable, CaseIterable {
        case display, window, application, mosaic

        public init(_ source: CaptureSource) {
            switch source {
            case .display: self = .display
            case .window: self = .window
            case .application: self = .application
            case .mosaic: self = .mosaic
            }
        }
    }

    /// What asked for the capture to start.
    public enum Trigger: String, Sendable, CaseIterable {
        case attach, sourceSwitch, rebuild
        /// A replacement started because the asked-for source failed and took the previous capture with it.
        case fallback

        /// Only a start a client asked for gets a replacement: a rebuild has its own retries, and a replacement that failed must not chain into another.
        public var startsReplacementOnFailure: Bool {
            switch self {
            case .attach, .sourceSwitch: true
            case .rebuild, .fallback: false
            }
        }
    }

    /// One per host `CaptureError` case, plus anything that is not one.
    public enum Failure: String, Sendable, CaseIterable {
        case screenRecordingDenied, sourceUnavailable, catalogUnavailable, streamStopped, streamFailed, encodingFailed, recoveryFailed, other
    }

    public enum ClientChange: String, Sendable, CaseIterable {
        /// A connection took the seat with the stream already described.
        case attached
        /// A connection took the seat before any description existed.
        case waiting
        /// A waiting connection got its description, and with it the picture.
        case described
        /// The served connection closed and the one it had replaced got the picture back.
        case handedOver
        case closedAttached, closedWaiting, paused, resumed
    }

    public enum RecoveryStep: String, Sendable, CaseIterable {
        case scheduled, rebuilt, rebuildFailed, gaveUp
    }

    public enum KeyframeOutcome: String, Sendable, CaseIterable {
        /// Asked while no encoder exists, so nothing can answer.
        case noEncoder
        /// No frame came for the request, so the held picture was encoded.
        case encodedHeldPicture
        /// No frame came and none was held, so the stream was asked to redraw.
        case askedStreamRedraw
    }

    public enum SwitchOutcome: String, Sendable, CaseIterable {
        case started, alreadyCapturing, noAudience, failed
    }

    public enum StopReason: String, Sendable, CaseIterable {
        case noViewers, pausedByClient
    }

    /// What the first-frame watchdog concluded.
    public enum NoFramesVerdict: String, Sendable, CaseIterable {
        case stillScreen, permissionDenied, failed
    }

    /// Where the coordinator believed a capture was running while the pipeline held none.
    public enum WedgeSite: String, Sendable, CaseIterable {
        case attach, sourceSwitch
    }

    /// What a notice to the phone said, in closed terms.
    public enum NoticeFacts: Sendable, Equatable {
        /// The phone's notice was taken down.
        case cleared
        case coded(NoticeCode)
        /// A message with no code, or one this build does not know.
        case uncoded

        public init(message: String?, code: String?) {
            if let known = code.flatMap(NoticeCode.init(rawValue:)) {
                self = .coded(known)
            } else {
                self = message == nil ? .cleared : .uncoded
            }
        }

        var analyticsValue: String {
            switch self {
            case .cleared: "cleared"
            case .coded(let code): code.rawValue
            case .uncoded: "uncoded"
            }
        }
    }

    /// The source in closed terms. The display flags are nil for anything that is not a display; `displayCount` is how many displays were up.
    public struct SourceFacts: Sendable, Equatable {
        public var kind: SourceKind
        public var displayIsBuiltin: Bool?
        public var displayIsMain: Bool?
        public var displayCount: Int?

        public init(kind: SourceKind, displayIsBuiltin: Bool? = nil, displayIsMain: Bool? = nil, displayCount: Int? = nil) {
            self.kind = kind
            self.displayIsBuiltin = displayIsBuiltin
            self.displayIsMain = displayIsMain
            self.displayCount = displayCount
        }
    }

    /// A capture failure in closed terms: which case, a stopped stream's ScreenCaptureKit code, and how many tries a give-up took.
    public struct FailureFacts: Sendable, Equatable {
        public var failure: Failure
        public var errorCode: Int?
        public var attempts: Int?

        public init(failure: Failure, errorCode: Int? = nil, attempts: Int? = nil) {
            self.failure = failure
            self.errorCode = errorCode
            self.attempts = attempts
        }
    }

    /// Who the picture is going to: the served connection (attached or waiting for a description) and the paused ones.
    public struct AudienceFacts: Sendable, Equatable {
        public var viewers: Int
        public var paused: Int

        public init(viewers: Int, paused: Int) {
            self.viewers = viewers
            self.paused = paused
        }

        /// The served connection, attached or waiting for a description, counts as the one viewer: the Mac sends the picture to one at a time.
        public init<Peer>(_ audience: VideoAudience<Peer>) {
            self.init(viewers: audience.isIdle ? 0 : 1, paused: audience.pausedConnections.count)
        }
    }

    /// The capture settings a start used, as their wire names.
    public struct CaptureFormat: Sendable, Equatable {
        public var resolution: String
        public var frameRate: Int
        public var codec: String

        public init(resolution: String, frameRate: Int, codec: String) {
            self.resolution = resolution
            self.frameRate = frameRate
            self.codec = codec
        }
    }
}

extension CaptureRecoveryBudget.Cause {
    /// The case name, with a stopped stream's ScreenCaptureKit code kept apart in ``streamErrorCode``.
    public var analyticsName: String {
        switch self {
        case .streamStopped: "streamStopped"
        case .encoderFailed: "encoderFailed"
        case .wokeFromSleep: "wokeFromSleep"
        case .displaysChanged: "displaysChanged"
        case .startFailed: "startFailed"
        }
    }

    public var streamErrorCode: Int? {
        if case .streamStopped(let code) = self { return code }
        return nil
    }
}
