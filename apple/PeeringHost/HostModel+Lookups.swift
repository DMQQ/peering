import CoreGraphics
import Foundation
import RemoteCore

extension HostModel {
    /// Matched on ID: the name is the client's to choose and two devices can share one.
    func isConnected(_ id: String) -> Bool {
        connectedClients.contains { $0.id == id }
    }

    func displayName(for clientID: String) -> String {
        clientNames[clientID] ?? clientID
    }

    /// nil when nothing is captured, not the last picture, which would claim the phone can see something it cannot.
    func snapshot(maxWidth: Int = 640) async -> CGImage? {
        await coordinator?.snapshot(maxWidth: maxWidth)
    }

    var capturingSourceTitle: String? {
        guard let capturingSource, let catalog else { return nil }
        return catalog.all.first { $0.source == capturingSource }?.title
    }

    /// A counter: the rate subtraction is ResourceMeter's. nil means not hosting yet, distinct from a coordinator that sent zero.
    var streamedBytes: UInt64? {
        guard let stats = coordinator?.streamStatistics else { return nil }
        // Widened to UInt64 from the streamer Int count; video and audio are counted separately and summed.
        return UInt64(max(0, stats.bytesSent + stats.audioBytesSent))
    }

    // MARK: - Device name

    /// The Computer Name from Sharing settings; the raw hostname is only a fallback.
    static var defaultDeviceName: String {
        if let localized = Host.current().localizedName, !localized.isEmpty {
            return localized
        }
        let host = ProcessInfo.processInfo.hostName
        let suffix = ".local"
        return host.hasSuffix(suffix) ? String(host.dropLast(suffix.count)) : host
    }
}
