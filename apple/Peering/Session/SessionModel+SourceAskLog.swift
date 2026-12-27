import Foundation
import PeeringKit
import RemoteCore
import os

/// What the phone asked the Mac to show, in the system log. Trap: a tap that changed nothing left no line on either end, and nobody could say whether the phone had sent the request or the Mac had dropped it.
extension SessionModel {
    /// One line for every source asked for: which, in place of which, by what code, and whether it left this phone.
    func logSourceAsk(_ source: CaptureSource, replacing previous: String?, fileID: String, function: String) {
        let asker = DiagnosticCaller.name(fileID: fileID, function: function)
        let line = "source asked: \(source.stableID) by \(asker), was \(previous ?? "none"), \(sourceAskOutcome)"
        if let activeSession { activeSession.logDiagnostic(line) } else { sessionLog.notice("\(line, privacy: .public)") }
    }

    /// For a tap that deliberately asks for nothing.
    func logSourceNotAsked(_ what: String, because reason: String, fileID: String = #fileID, function: String = #function) {
        let line = "source not asked: \(what) by \(DiagnosticCaller.name(fileID: fileID, function: function)), \(reason)"
        if let activeSession { activeSession.logDiagnostic(line) } else { sessionLog.notice("\(line, privacy: .public)") }
    }

    /// The command goes through ``ClientSession/send(_:)``, which drops it without a word unless the session is ready.
    private var sourceAskOutcome: String {
        guard let activeSession else { return "not sent: no session is on screen" }
        guard let wire = activeSession.wire else { return "not sent: the session has no connection (\(activeSession.phase.logName))" }
        return wire.isReady ? "sent on dial \(activeSession.lifecycle.dialNumber)" : "not sent: the connection is not ready (\(activeSession.phase.logName))"
    }
}
