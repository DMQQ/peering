import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

/// Sends ``HostVideoEvent``s: what the Mac does with the picture, step by step, so a session the phone saw as black can be read from PostHog without the Mac's log.
extension HostTelemetry {
    private static let videoLimiter = OSAllocatedUnfairLock(initialState: HostDiagnosticLimiter<HostVideoEvent.Name>())

    static func video(_ event: HostVideoEvent) {
        guard Analytics.isEnabled, let held = videoLimiter.withLock({ $0.admit(event.name, at: .now) }) else { return }
        var properties: [String: Any] = event.properties
        if held > 0 { properties[heldBackKey] = held }
        if let sessionRef = HostSessionFacts.shared.soleSessionRef { properties[sessionRefKey] = sessionRef }
        Analytics.send(event.name.rawValue, properties)
    }

    private static let heldBackKey = "held_back"
    private static let sessionRefKey = "session_ref"
}

extension HostVideoEvent.SourceFacts {
    /// The source as it stands now: for a display whether it is the built-in panel and the main one, and how many displays are up. External monitors have been the hard cases.
    init(_ source: CaptureSource) {
        var displayIsBuiltin: Bool?
        var displayIsMain: Bool?
        if case .display(let id) = source {
            displayIsBuiltin = CGDisplayIsBuiltin(id) != 0
            displayIsMain = CGDisplayIsMain(id) != 0
        }
        self.init(kind: HostVideoEvent.SourceKind(source), displayIsBuiltin: displayIsBuiltin, displayIsMain: displayIsMain, displayCount: Self.activeDisplayCount)
    }

    private static var activeDisplayCount: Int? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return nil }
        return Int(count)
    }
}

extension HostVideoEvent.FailureFacts {
    /// Anything that is not a ``CaptureError`` keeps only its code.
    init(_ error: Error) {
        guard let capture = error as? CaptureError else {
            self.init(failure: .other, errorCode: HostTelemetry.errorCode(of: error))
            return
        }
        switch capture {
        case .screenRecordingDenied: self.init(failure: .screenRecordingDenied)
        case .sourceUnavailable: self.init(failure: .sourceUnavailable)
        case .catalogUnavailable: self.init(failure: .catalogUnavailable)
        case .streamStopped(let code, _): self.init(failure: .streamStopped, errorCode: code)
        case .streamFailed: self.init(failure: .streamFailed)
        case .encodingFailed: self.init(failure: .encodingFailed)
        case .recoveryFailed(let attempts): self.init(failure: .recoveryFailed, attempts: attempts)
        }
    }
}
