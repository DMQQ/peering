import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

private let windowsLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

extension VideoCoordinator {
    /// Once a second from the host's sampler. While one application is on the phone, builds its capture again when it opens or closes a window, so what it opens (Xcode's Organizer, say) is in the picture and can be clicked.
    func checkApplicationWindows() {
        let (live, streaming) = lock.withLock { (capture.live, audience.served != nil) }
        guard streaming, case .application(let processID)? = live else {
            lock.withLock { applicationWindows.reset() }
            return
        }
        let windows = Self.windowIDs(ofProcess: processID)
        let rebuild = lock.withLock { applicationWindows.observe(processID: processID, windows: windows, at: .now) }
        guard rebuild else { return }
        windowsLog.notice("the application's windows changed (\(windows.count, privacy: .public) now); building its capture again")
        pipeline.forgetWindowList()
        lock.withLock { scheduleLifecycleLocked { [weak self] in await self?.rebuildForWindowChange(of: .application(processID)) } }
    }

    private func rebuildForWindowChange(of source: CaptureSource) async {
        // A source switch or a detach that came first has already replaced what this was meant to rebuild.
        guard lock.withLock({ !audience.isIdle && capture.live == source }) else { return }
        await pipeline.stop()
        do {
            try await startCapture(source, trigger: .rebuild)
            pipeline.requestKeyframe()
        } catch {
            windowsLog.error("could not build the capture again after a window change: \(String(describing: error), privacy: .public)")
            recover(from: .startFailed, reporting: error as? CaptureError)
        }
    }

    /// Windows a person would call windows: on screen, at the normal level, and not a sliver. Matches the capture's own filter closely enough to notice what it would add.
    private static func windowIDs(ofProcess processID: Int32) -> Set<UInt32> {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        var ids = Set<UInt32>()
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? Int32) == processID,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
                  let bounds = info[kCGWindowBounds as String] as? [String: Double],
                  (bounds["Width"] ?? 0) >= 40, (bounds["Height"] ?? 0) >= 40,
                  let id = info[kCGWindowNumber as String] as? UInt32
            else { continue }
            ids.insert(id)
        }
        return ids
    }
}
