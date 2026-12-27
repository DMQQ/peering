import Foundation
import RemoteCore

/// Short names for the log. Written out case by case because describing the values would print what they carry: a pairing code, a failure's sentence, clock instants.
extension ClientSession.Phase {
    public var logName: String {
        switch self {
        case .idle: "idle"
        case .connecting: "connecting"
        case .handshaking: "handshaking"
        case .confirming: "confirming"
        case .ready: "ready"
        case .failed: "failed"
        case .disconnected: "disconnected"
        }
    }
}

extension SessionLifecycle.Dial {
    var logText: String { "\(intent) dial \(number)" }
}

extension SessionLifecycle.State {
    public var logText: String {
        switch self {
        case .idle: "idle"
        case .dialling(let progress, let run): "dialling (\(progress), \(run.dial.logText))"
        case .ready(let dial): "ready (\(dial.logText))"
        case .waiting(.armed, let run): "waiting (armed, attempt \(run.attempt) after \(run.dial.logText))"
        case .waiting(.held, let run): "waiting (held until the app is in front, attempt \(run.attempt) after \(run.dial.logText))"
        case .gaveUp(let gaveUp): gaveUp.isWatchingForMac ? "gave up (still watching for the Mac)" : "gave up"
        case .ended(let ending, _, _): "ended (\(Self.name(of: ending)))"
        }
    }

    private static func name(of ending: SessionLifecycle.Ending) -> String {
        switch ending {
        case .byPerson: "by the person"
        case .byMac: "by the Mac"
        case .allowanceSpent: "relay allowance spent"
        case .failed(let reason): "failed: \(reason?.rawValue ?? "no reason given")"
        case .keepsDropping: "keeps dropping"
        }
    }
}

extension SessionLifecycle.Event {
    public var logText: String {
        switch self {
        case .opened(let takingOver): takingOver ? "opened, taking over" : "opened"
        case .restoredAtLaunch: "restored at launch"
        case .handedOver: "handed over"
        case .wire(let phase, let dial, let failure):
            "wire \(phase.logName)\(failure?.reason.map { ": \($0.rawValue)" } ?? "") (dial \(dial))"
        case .dialUnavailable: "dial unavailable"
        case .personEnded: "person ended"
        case .appEndedSession: "app ended the session"
        case .macAskedToStop: "Mac asked to stop"
        case .allowanceSpent: "relay allowance spent"
        case .appEnteredBackground: "app entered the background"
        case .appReturned(let canDialNow): "app returned (\(canDialNow ? "can" : "cannot") dial now)"
        case .redialTimerFired(let pictureInPictureIsActive): pictureInPictureIsActive ? "redial timer fired, picture in picture up" : "redial timer fired"
        case .reachabilityChanged(let canDialNow): "reachability changed (\(canDialNow ? "can" : "cannot") dial now)"
        case .retryPressed: "retry pressed"
        case .reconnectWindowChecked: "reconnect window checked"
        }
    }
}
