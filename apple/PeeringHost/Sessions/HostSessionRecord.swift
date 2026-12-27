import Foundation
import PeeringKit
import RemoteCore

typealias HostSessionRecord = HostSessionHistory.Record

extension HostSessionRecord {
    var duration: TimeInterval { max(0, ended.timeIntervalSince(started)) }

    var durationDescription: String {
        TerminalCommandFinishDetector.spokenDuration(duration)
    }

    var bytesDescription: String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: Int64(bytes))
    }

    var startedDescription: String {
        let formatter = DateFormatter()
        formatter.dateFormat = Calendar.current.isDateInToday(started) ? "HH:mm" : "d MMM, HH:mm"
        return formatter.string(from: started)
    }
}
