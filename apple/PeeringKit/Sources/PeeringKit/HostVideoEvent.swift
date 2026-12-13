import Foundation
import RemoteCore

/// Every capture and video diagnostic the Mac host sends, each with its facts. The only place an event name or property key is spelled, so the call sites cannot drift apart. The facts are closed sets and counts: see `HostVideoEvent+Facts.swift`.
public enum HostVideoEvent: Sendable, Equatable {
    case captureStarted(source: SourceFacts, trigger: CaptureTrigger, startMilliseconds: Int, format: CaptureFormat)
    /// `pipelineEmpty`: the start had already torn down the previous capture, so nothing is streaming now.
    case captureFailed(source: SourceFacts, trigger: CaptureTrigger, failure: FailureFacts, pipelineEmpty: Bool)
    case captureFirstFrame(source: SourceFacts, milliseconds: Int, idleSamples: Int)
    case captureNoFrames(source: SourceFacts, verdict: NoFramesVerdict, framesDelivered: Int, idleSamples: Int)
    case captureRecovery(step: RecoveryStep, cause: CaptureRecoveryBudget.Cause?, attempts: Int?, delay: Duration?)
    /// The coordinator named a running capture while the pipeline held none, so no start comes and no picture either.
    case captureWedged(source: SourceFacts, site: WedgeSite)
    case captureStopped(StopReason)
    case sourceRequested(source: SourceFacts, outcome: SwitchOutcome)
    case videoClient(change: ClientChange, audience: AudienceFacts)
    case keyframe(outcome: KeyframeOutcome, source: SourceFacts?)
    case noticeSent(NoticeFacts)
    case health(source: SourceFacts?, interval: HostVideoHealth.Interval, transport: VideoTransport)

    public enum Name: String, Sendable, CaseIterable {
        case captureStarted = "host_capture_started"
        case captureFailed = "host_capture_failed"
        case captureFirstFrame = "host_capture_first_frame"
        case captureNoFrames = "host_capture_no_frames"
        case captureRecovery = "host_capture_recovery"
        case captureWedged = "host_capture_wedged"
        case captureStopped = "host_capture_stopped"
        case sourceRequested = "host_source_requested"
        case videoClient = "host_video_client"
        case keyframe = "host_keyframe"
        case noticeSent = "host_notice_sent"
        case health = "host_video_health"
    }

    /// Ten minutes caps a reported duration: past that the number says "never" as well as any larger one would.
    public static let longestReportedMilliseconds = 600_000

    public var name: Name {
        switch self {
        case .captureStarted: .captureStarted
        case .captureFailed: .captureFailed
        case .captureFirstFrame: .captureFirstFrame
        case .captureNoFrames: .captureNoFrames
        case .captureRecovery: .captureRecovery
        case .captureWedged: .captureWedged
        case .captureStopped: .captureStopped
        case .sourceRequested: .sourceRequested
        case .videoClient: .videoClient
        case .keyframe: .keyframe
        case .noticeSent: .noticeSent
        case .health: .health
        }
    }

    public var properties: [String: any Sendable] {
        var properties = Properties()
        switch self {
        case .captureStarted(let source, let trigger, let milliseconds, let format):
            properties.add(source)
            properties[.trigger] = trigger.rawValue
            properties[.milliseconds] = Self.reported(milliseconds)
            properties[.resolution] = format.resolution
            properties[.frameRate] = format.frameRate
            properties[.codec] = format.codec
        case .captureFailed(let source, let trigger, let failure, let pipelineEmpty):
            properties.add(source)
            properties[.trigger] = trigger.rawValue
            properties.add(failure)
            properties[.pipelineEmpty] = pipelineEmpty
        case .captureFirstFrame(let source, let milliseconds, let idleSamples):
            properties.add(source)
            properties[.milliseconds] = Self.reported(milliseconds)
            properties[.idleSamples] = idleSamples
        case .captureNoFrames(let source, let verdict, let framesDelivered, let idleSamples):
            properties.add(source)
            properties[.verdict] = verdict.rawValue
            properties[.framesDelivered] = framesDelivered
            properties[.idleSamples] = idleSamples
        case .captureRecovery(let step, let cause, let attempts, let delay):
            properties[.step] = step.rawValue
            properties[.cause] = cause?.analyticsName
            properties[.errorCode] = cause?.streamErrorCode
            properties[.attempts] = attempts
            properties[.delaySeconds] = delay.map { Int($0.secondsValue.rounded()) }
        case .captureWedged(let source, let site):
            properties.add(source)
            properties[.site] = site.rawValue
        case .captureStopped(let reason):
            properties[.reason] = reason.rawValue
        case .sourceRequested(let source, let outcome):
            properties.add(source)
            properties[.outcome] = outcome.rawValue
        case .videoClient(let change, let audience):
            properties[.change] = change.rawValue
            properties[.viewers] = audience.viewers
            properties[.paused] = audience.paused
        case .keyframe(let outcome, let source):
            if let source { properties.add(source) }
            properties[.outcome] = outcome.rawValue
        case .noticeSent(let notice):
            properties[.notice] = notice.analyticsValue
        case .health(let source, let interval, let transport):
            if let source { properties.add(source) }
            properties.add(interval)
            properties[.transport] = transport.rawValue
        }
        return properties.values
    }

    static func reported(_ milliseconds: Int) -> Int {
        min(max(milliseconds, 0), longestReportedMilliseconds)
    }
}
