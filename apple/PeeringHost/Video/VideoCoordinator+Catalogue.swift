import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import RemoteCore
import os

extension VideoCoordinator {
/// Re-reads the source list and offers it to ``onCatalog``.
    func forgetWindowListIfStale() {
        pipeline.forgetWindowListIfStale()
    }

    /// Drops the cached window list and sends the phone a fresh one, for a change this host made.
    func refreshWindowList() {
        pipeline.forgetWindowList()
        refreshCatalog(immediate: true)
    }

    func refreshCatalog(immediate: Bool = false) {
        lock.withLock {
            if let pending = pendingCatalogPush {
                guard immediate, pendingCatalogPushIsWaiting else { return }
                pending.cancel()
            }
            let since = lastCatalogPushAt.map { Date().timeIntervalSince($0) } ?? .infinity
            let wait = immediate ? 0 : max(0, Self.catalogPushInterval - since)
            pendingCatalogPushID &+= 1
            let id = pendingCatalogPushID
            pendingCatalogPushIsWaiting = wait > 0
            pendingCatalogPush = Task { [weak self] in
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard let self else { return }
                let current = self.lock.withLock { () -> Bool in
                    guard self.pendingCatalogPushID == id else { return false }
                    self.lastCatalogPushAt = Date()
                    self.pendingCatalogPush = nil
                    self.pendingCatalogPushIsWaiting = false
                    return true
                }
                guard current else { return }
                await self.pushCatalog()
            }
        }
    }

    static let catalogPushInterval: TimeInterval = 3

    func pushCatalog() async {
        do {
            let catalog = try await pipeline.catalog()

            // No "unchanged" check here: a host-wide one suppressed the push for every later client, leaving
            // empty pickers. Each ``HostSession`` deduplicates.
            onCatalog?(catalog)
            let line = Self.logLine(for: catalog)
            if lock.withLock({ catalogLine.passes(line) }) { coordinatorLog.notice("\(line, privacy: .public)") }
        } catch {
            Analytics.failed(error, in: .capture)
            coordinatorLog.notice("""
                could not read the capture catalogue: \(error.localizedDescription, privacy: .public)
                """)
        }
    }

    /// Counts only. The Space and preview counts are what tell a host that never saw a desktop from one that did.
    private static func logLine(for catalog: CaptureCatalog) -> String {
        """
        capture catalogue · \(catalog.displays.count) display(s), \
        \(catalog.applications.count) application(s), \
        \(catalog.windows.count) window(s), \
        \(catalog.installedApplications.count) installed application(s), \
        \(catalog.spaceInfo?.displays.count ?? 0) display(s) with \
        \(catalog.spaceInfo?.totalCount ?? 0) space(s) \
        and \(catalog.spaceInfo?.previews.count ?? 0) preview(s)
        """
    }
}
