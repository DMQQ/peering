import Foundation
import RemoteCore
import ScreenCaptureKit

///
/// `-3821` and `-3801` are states the host recovers from rather than fatal errors: the first
/// means the display configuration changed or the Mac woke from sleep, so the stream is rebuilt
/// and the client re-keyed; the second means Screen Recording was never granted, or was revoked
/// between launches. Every other code keeps its own wording, so it stays searchable.
enum CaptureError: LocalizedError, Equatable, CustomStringConvertible {
    case screenRecordingDenied
    /// The first text is shown on this Mac and may quote a window title. Wherever it does, `logged` stands in for it in the log.
    case sourceUnavailable(String, logged: String? = nil)
    case catalogUnavailable
    case streamStopped(code: Int, description: String)
    case streamFailed(String)
    case encodingFailed(String)
    case recoveryFailed(attempts: Int)

    static let sourceNoLongerAvailable = CaptureError.sourceUnavailable("That capture source is no longer available.")

    var errorDescription: String? {
        switch self {
        case .screenRecordingDenied:
            return """
                macOS is not letting this app record the screen. Grant Screen Recording in \
                System Settings → Privacy & Security, then relaunch. Consent is read when \
                the process starts, so a grant made while it is running does nothing.
                """

        case .sourceUnavailable(let detail, _):
            return detail

        case .catalogUnavailable:
            return "No capture sources have been enumerated yet."

        case .streamStopped(let code, let description):
            return "Capture stopped (\(code)): \(description)"

        case .streamFailed(let detail):
            return "Capture could not start: \(detail)"

        case .encodingFailed(let detail):
            return "The encoder rejected a frame: \(detail)"

        case .recoveryFailed(let attempts):
            return String(localized: "Capture could not be restored after \(attempts) tries.")
        }
    }

    /// What a log line may carry, in the shape the case had when it was printed by reflection: `ErrorDetail` reads the case name from the text before the bracket.
    var logText: String {
        switch self {
        case .screenRecordingDenied: "screenRecordingDenied"
        case .sourceUnavailable(let detail, let logged): "sourceUnavailable(\(logged ?? detail))"
        case .catalogUnavailable: "catalogUnavailable"
        case .streamStopped(let code, let description): "streamStopped(\(code): \(description))"
        case .streamFailed(let detail): "streamFailed(\(detail))"
        case .encodingFailed(let detail): "encodingFailed(\(detail))"
        case .recoveryFailed(let attempts): "recoveryFailed(attempts: \(attempts))"
        }
    }

    /// The log text, so no site that prints the error with `String(describing:)` can print a title.
    var description: String { logText }

/// What the phone is told about this, or nothing when it is not the phone's business.
///
/// A denial is the one failure the phone is otherwise blind to, and it arrives as a connection
/// that works with no frames behind it. The rest either recover by themselves or show as a
/// picture that stopped, which the client already has words for.
    var clientNotice: NoticePayload? {
        switch self {
        case .screenRecordingDenied:
            return NoticePayload(
                message: "This Mac cannot record its screen. Someone there has to allow Screen Recording for Peering in System Settings, then quit Peering on the Mac and open it again.",
                symbol: "rectangle.slash",
                code: NoticeCode.screenRecordingDenied.rawValue
            )
        case .recoveryFailed:
            return NoticePayload(
                message: String(localized: "The picture stopped and this Mac could not start it again. Reconnect to try once more, or check Screen Recording and the display on the Mac."),
                symbol: "exclamationmark.triangle",
                code: NoticeCode.captureRecoveryFailed.rawValue
            )
        case .sourceUnavailable, .catalogUnavailable, .streamStopped, .streamFailed, .encodingFailed:
            return nil
        }
    }

    /// Denied recording and a system-stopped stream are states the host recovers from and tells the phone about.
    var isExpectedState: Bool {
        switch self {
        case .screenRecordingDenied, .streamStopped: return true
        case .sourceUnavailable, .catalogUnavailable, .streamFailed, .encodingFailed, .recoveryFailed: return false
        }
    }

    static func from(_ error: Error) -> CaptureError {
        let nsError = error as NSError
        guard nsError.domain == SCStreamError.errorDomain,
              let code = SCStreamError.Code(rawValue: nsError.code)
        else {
            return .streamFailed(nsError.localizedDescription)
        }

        switch code {
        case .userDeclined:
            return .screenRecordingDenied

        case .systemStoppedStream:
            return .streamStopped(
                code: nsError.code,
                description: """
                    the system stopped it: the display configuration changed, or the Mac \
                    woke from sleep
                    """
            )

        default:
            return .streamStopped(code: nsError.code, description: nsError.localizedDescription)
        }
    }
}
