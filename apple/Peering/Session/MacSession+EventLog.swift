import Foundation
import PeeringKit
import RemoteCore
import os

extension MacSession {
    /// A diagnostic line for the session log, stamped with the time it happened: where the connection went, why it dropped, what the phone was doing meanwhile. Kept before the session is ready too, so a failed attempt explains itself.
    func logEvent(_ line: String, toSystemLog: Bool = true) {
        // Also to the system log, which stamps milliseconds: the lines here have only seconds, too coarse to time a path switch.
        if toSystemLog { logDiagnostic(line) }
        let stamped = Self.stamp(line)
        if activeSessionHistoryID != nil {
            activeSessionLogs.append(stamped)
            trim(&activeSessionLogs)
        } else {
            preReadyLogs.append(stamped)
            trim(&preReadyLogs)
        }
    }

    /// To the system log only, under this object's tag: for what explains a session to whoever reads an export and is no news to the person using it.
    func logDiagnostic(_ line: String) {
        sessionLog.notice("(\(self.logTag, privacy: .public)) \(line, privacy: .public)")
    }

    var logTag: String { lifetime.tag }

    /// A command that changes what the Mac shows, as it leaves, or why it did not: ``ClientSession/send(_:)`` drops a command without a word unless the session is ready.
    func logIfItChangesWhatIsShown(_ command: RemoteCommand) {
        guard let text = DiagnosticCommandText.shownChange(command) else { return }
        logDiagnostic(wire?.isReady == true ? "command sent: \(text)" : "command not sent, the connection is not ready (\(phase.logName)): \(text)")
    }

    /// The Mac this object is for, as the first characters of its ID: enough to tell two Macs apart in a log without naming either.
    var macTag: String { hostID.map { String($0.prefix(4)) } ?? "unknown" }

    /// The notes shown as banners are filed in the log with their time as well.
    static func stamp(_ line: String, at moment: Date = Date()) -> String {
        let time = moment.formatted(.verbatim(
            "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: .current,
            calendar: .current
        ))
        return "\(time)  \(line)"
    }

    private func trim(_ lines: inout [String]) {
        if lines.count > Self.sessionLogLimit { lines.removeFirst(lines.count - Self.sessionLogLimit) }
    }

    func logPhase(_ phase: ClientSession.Phase, toSystemLog: Bool = true) {
        let path = connectionPath.map { " over \($0.rawValue)" } ?? ""
        switch phase {
        case .idle: break
        case .connecting: logEvent("Connecting\(path)", toSystemLog: toSystemLog)
        case .handshaking: logEvent("Handshaking\(path)", toSystemLog: toSystemLog)
        case .confirming: logEvent("Waiting for the pairing code to be confirmed", toSystemLog: toSystemLog)
        case .ready: logEvent("Connected\(path)", toSystemLog: toSystemLog)
        case .failed(let message): logEvent("Failed: \(message)", toSystemLog: toSystemLog)
        case .disconnected: logEvent("Disconnected", toSystemLog: toSystemLog)
        }
    }

    func logHello(_ hello: ServerHello) {
        let platform = hello.hostPlatform ?? "unknown platform"
        // Not to the system log: it carries the Mac's name.
        logEvent("Host \(hello.hostName), protocol \(hello.protocolVersion), \(platform)", toSystemLog: false)
        logDiagnostic("hello from mac \(String(hello.serverID.prefix(4))): \(DiagnosticHeader.macBuild(HostBuild(hello: hello))), protocol \(hello.protocolVersion), \(platform)")
    }
}

extension MacSession {
    /// One line a minute: enough to see a connection degrade over a session without a line per ping.
    func logLatencyIfDue(_ milliseconds: Double) {
        let now = Date()
        if let last = lastLatencyLogAt, now.timeIntervalSince(last) < 60 { return }
        lastLatencyLogAt = now
        var parts = ["Latency \(Int(milliseconds.rounded())) ms"]
        if let path = pathLatencyMilliseconds, pathLatencyIsDirect { parts.append("path \(Int(path.rounded())) ms") }
        if videoFramesPerSecond > 0 { parts.append("\(Int(videoFramesPerSecond.rounded())) fps") }
        if datagramLoss > 0 { parts.append("\((datagramLoss * 100).formatted(.number.precision(.fractionLength(1))))% picture loss") }
        let dropped = renderer.currentSnapshot.framesDropped
        if dropped > 0 { parts.append("\(dropped) frames dropped") }
        let bytes = activeSessionBytes + max(0, renderer.currentSnapshot.bytesReceived - lastBandwidthSampleBytes)
        parts.append("\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) received")
        logEvent(parts.joined(separator: ", "), toSystemLog: false)
        logHealth(latencyMilliseconds: milliseconds, bytes: bytes)
    }

    /// The same minute, for the system log: counts that cannot hide behind a rounded rate. A session whose picture froze read "0 fps" here and nothing said whether frames had stopped arriving or stopped being shown.
    private func logHealth(latencyMilliseconds: Double, bytes: Int64) {
        let picture = renderer.currentSnapshot
        let path = sessionPath?.current.rawValue ?? "none"
        logDiagnostic("""
            health: latency \(Int(latencyMilliseconds.rounded())) ms on \(path), \(Int(videoFramesPerSecond.rounded())) fps, \
            frames shown \(picture.framesEnqueued), discarded \(picture.framesDropped), \(bytes / 1024) KB received, \
            picture loss \((datagramLoss * 100).formatted(.number.precision(.fractionLength(1))))%
            """)
    }
}
