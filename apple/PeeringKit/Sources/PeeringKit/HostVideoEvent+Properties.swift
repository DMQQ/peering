import Foundation

extension HostVideoEvent {
    /// Every property key a video event uses. A new key is a new case, so a misspelling cannot ship.
    enum Key: String, CaseIterable {
        case sourceKind = "source_kind"
        case displayBuiltin = "display_builtin"
        case displayMain = "display_main"
        case displays
        case trigger
        case milliseconds = "ms"
        case resolution
        case frameRate = "frame_rate"
        case codec
        case failure
        case errorCode = "error_code"
        case attempts
        case pipelineEmpty = "pipeline_empty"
        case idleSamples = "idle_samples"
        case verdict
        case framesDelivered = "frames_delivered"
        case framesEncoded = "frames_encoded"
        case encoderDropped = "encoder_dropped"
        case framesSent = "frames_sent"
        case sendDropped = "send_dropped"
        case droppedAwaitingKeyframe = "dropped_awaiting_keyframe"
        case keyframesSent = "keyframes_sent"
        case kilobitsPerSecond = "kbps"
        case intervalSeconds = "interval_s"
        case step
        case cause
        case delaySeconds = "delay_s"
        case site
        case reason
        case outcome
        case change
        case viewers
        case paused
        case notice
        case transport
    }

    /// Collects one event's properties. Assigning nil leaves a key out rather than sending a null.
    struct Properties {
        private(set) var values: [String: any Sendable] = [:]

        subscript(key: Key) -> (any Sendable)? {
            get { values[key.rawValue] }
            set { values[key.rawValue] = newValue }
        }

        mutating func add(_ source: SourceFacts) {
            self[.sourceKind] = source.kind.rawValue
            self[.displayBuiltin] = source.displayIsBuiltin
            self[.displayMain] = source.displayIsMain
            self[.displays] = source.displayCount
        }

        mutating func add(_ failure: FailureFacts) {
            self[.failure] = failure.failure.rawValue
            self[.errorCode] = failure.errorCode
            self[.attempts] = failure.attempts
        }

        mutating func add(_ interval: HostVideoHealth.Interval) {
            let counts = interval.counts
            self[.framesDelivered] = counts.framesDelivered
            self[.idleSamples] = counts.idleSamples
            self[.framesEncoded] = counts.framesEncoded
            self[.encoderDropped] = counts.encoderDropped
            self[.framesSent] = counts.framesSent
            self[.sendDropped] = counts.sendDropped
            self[.droppedAwaitingKeyframe] = counts.droppedAwaitingKeyframe
            self[.keyframesSent] = counts.keyframesSent
            self[.kilobitsPerSecond] = interval.kilobitsPerSecond
            self[.intervalSeconds] = interval.seconds
        }
    }
}
