import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct HostVideoEventTests {
    private let window = HostVideoEvent.SourceFacts(kind: .window, displayCount: 2)

    @Test func sourceKindNamesTheCaseAndNeverTheIdentifier() {
        #expect(HostVideoEvent.SourceKind(.display(69_734_272)) == .display)
        #expect(HostVideoEvent.SourceKind(.window(4_242)) == .window)
        #expect(HostVideoEvent.SourceKind(.application(901)) == .application)
    }

    /// Reports are filed under these names, so a rename silently empties the ones built on it.
    @Test func theEventNamesAreTheOnesReportsAreBuiltOn() {
        #expect(Set(HostVideoEvent.Name.allCases.map(\.rawValue)) == [
            "host_capture_started", "host_capture_failed", "host_capture_first_frame", "host_capture_no_frames",
            "host_capture_recovery", "host_capture_wedged", "host_capture_stopped", "host_source_requested",
            "host_video_client", "host_keyframe", "host_notice_sent", "host_video_health",
        ])
    }

    @Test func thePropertyKeysAreTheOnesReportsAreBuiltOn() {
        #expect(Set(HostVideoEvent.Key.allCases.map(\.rawValue)) == [
            "source_kind", "display_builtin", "display_main", "displays", "trigger", "ms", "resolution", "frame_rate", "codec",
            "failure", "error_code", "attempts", "pipeline_empty", "idle_samples", "verdict", "frames_delivered", "frames_encoded",
            "encoder_dropped", "frames_sent", "send_dropped", "dropped_awaiting_keyframe", "keyframes_sent", "kbps", "interval_s",
            "step", "cause", "delay_s", "site", "reason", "outcome", "change", "viewers", "paused", "notice", "transport",
        ])
    }

    @Test func aCaptureStartCarriesItsSourceTriggerTimeAndFormat() {
        let event = HostVideoEvent.captureStarted(
            source: HostVideoEvent.SourceFacts(kind: .display, displayIsBuiltin: false, displayIsMain: false, displayCount: 2),
            trigger: .attach, startMilliseconds: 180,
            format: HostVideoEvent.CaptureFormat(resolution: "full", frameRate: 60, codec: "hevc")
        )
        let properties = event.properties
        #expect(event.name.rawValue == "host_capture_started")
        #expect(properties["source_kind"] as? String == "display")
        #expect(properties["display_builtin"] as? Bool == false)
        #expect(properties["displays"] as? Int == 2)
        #expect(properties["trigger"] as? String == "attach")
        #expect(properties["ms"] as? Int == 180)
        #expect(properties["codec"] as? String == "hevc")
    }

    @Test func absentFactsAreLeftOutRatherThanSentAsNull() {
        let properties = HostVideoEvent.captureFailed(
            source: window, trigger: .sourceSwitch, failure: HostVideoEvent.FailureFacts(failure: .sourceUnavailable), pipelineEmpty: true
        ).properties
        #expect(properties["failure"] as? String == "sourceUnavailable")
        #expect(properties["pipeline_empty"] as? Bool == true)
        #expect(properties.keys.contains("error_code") == false)
        #expect(properties.keys.contains("display_builtin") == false)
    }

    @Test func aStoppedStreamsRecoveryKeepsItsScreenCaptureKitCode() {
        let properties = HostVideoEvent.captureRecovery(
            step: .scheduled, cause: .streamStopped(code: -3821), attempts: 2, delay: .seconds(4)
        ).properties
        #expect(properties["cause"] as? String == "streamStopped")
        #expect(properties["error_code"] as? Int == -3821)
        #expect(properties["delay_s"] as? Int == 4)
    }

    @Test func aReportedDurationIsClampedToTenMinutesAndNeverNegative() {
        let late = HostVideoEvent.captureFirstFrame(source: window, milliseconds: 9_000_000, idleSamples: 0).properties
        let early = HostVideoEvent.captureFirstFrame(source: window, milliseconds: -5, idleSamples: 0).properties
        #expect(late["ms"] as? Int == HostVideoEvent.longestReportedMilliseconds)
        #expect(early["ms"] as? Int == 0)
    }

    @Test func aNoticeWithAKnownCodeIsReportedByItsCode() {
        let notice = HostVideoEvent.NoticeFacts(message: "The picture stopped", code: NoticeCode.captureRecoveryFailed.rawValue)
        #expect(notice == .coded(.captureRecoveryFailed))
        #expect(HostVideoEvent.noticeSent(notice).properties["notice"] as? String == "capture-recovery-failed")
    }

    @Test func aNoticeWithNoMessageIsReportedAsCleared() {
        let notice = HostVideoEvent.NoticeFacts(message: nil, code: nil)
        #expect(notice == .cleared)
        #expect(HostVideoEvent.noticeSent(notice).properties["notice"] as? String == "cleared")
    }

    @Test func aMessageWithAnUnknownCodeIsUncodedRatherThanCleared() {
        #expect(HostVideoEvent.NoticeFacts(message: "Something new", code: "from-a-newer-build") == .uncoded)
        #expect(HostVideoEvent.NoticeFacts(message: "Something new", code: nil) == .uncoded)
    }

    @Test func aKeyframeWithoutASourceCarriesNoSourceKeys() {
        let properties = HostVideoEvent.keyframe(outcome: .noEncoder, source: nil).properties
        #expect(properties["outcome"] as? String == "noEncoder")
        #expect(properties.keys.contains("source_kind") == false)
        #expect(properties.keys.contains("displays") == false)
    }

    @Test func aRecoveryWithoutACauseOrDelayLeavesThoseKeysOut() {
        let properties = HostVideoEvent.captureRecovery(step: .gaveUp, cause: nil, attempts: 6, delay: nil).properties
        #expect(properties["step"] as? String == "gaveUp")
        #expect(properties["attempts"] as? Int == 6)
        #expect(properties.keys.contains("cause") == false)
        #expect(properties.keys.contains("delay_s") == false)
    }

    @Test func aRecoveryCauseOtherThanAStoppedStreamHasNoErrorCode() {
        let properties = HostVideoEvent.captureRecovery(step: .scheduled, cause: .wokeFromSleep, attempts: nil, delay: .seconds(1)).properties
        #expect(properties["cause"] as? String == "wokeFromSleep")
        #expect(properties.keys.contains("error_code") == false)
    }

    @Test func aHealthReportCarriesTheIntervalAndItsTransport() {
        let counts = HostVideoHealth(
            framesDelivered: 1, idleSamples: 2, framesEncoded: 3, encoderDropped: 4, framesSent: 5,
            sendDropped: 6, droppedAwaitingKeyframe: 7, keyframesSent: 8, bytesSent: 9
        )
        let interval = HostVideoHealth.Interval(counts: counts, kilobitsPerSecond: 10, seconds: 60)
        let properties = HostVideoEvent.health(source: nil, interval: interval, transport: .control).properties
        #expect(properties["dropped_awaiting_keyframe"] as? Int == 7)
        #expect(properties["kbps"] as? Int == 10)
        #expect(properties["transport"] as? String == "control")
        #expect(properties.keys.contains("source_kind") == false)
    }
}
