import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoCoordinator {
    func forgetWindowListIfStale() {
        pipeline.forgetWindowListIfStale()
    }

    /// Drops the cached window list and sends the phone a fresh one, for a change this host made.
    func refreshWindowList() {
        pipeline.forgetWindowList()
        refreshCatalog(immediate: true)
    }

    /// Re-reads the source list and offers it to ``Reports/onCatalog``, at most once an interval unless it cannot wait.
    func refreshCatalog(immediate: Bool = false) {
        let superseded = lock.withLock { () -> Task<Void, Never>? in
            guard let push = catalogPushes.ask(immediate: immediate, now: Date()) else { return nil }
            let superseded = pendingCatalogPush
            pendingCatalogPush = Task { [weak self] in
                if push.wait > 0 { try? await Task.sleep(for: .seconds(push.wait)) }
                guard let self else { return }
                let current = self.lock.withLock { () -> Bool in
                    guard self.catalogPushes.begin(push.id, now: Date()) else { return false }
                    self.pendingCatalogPush = nil
                    return true
                }
                guard current else { return }
                await self.pushCatalog()
            }
            return superseded
        }
        // Only to end its wait early: the schedule already refuses to begin a push that a newer one replaced.
        superseded?.cancel()
    }

    static let catalogPushInterval: TimeInterval = 3

    func pushCatalog() async {
        do {
            let catalog = try await pipeline.catalog()

            // No "unchanged" check here: a host-wide one suppressed the push for every later client, leaving
            // empty pickers. Each ``HostSession`` deduplicates.
            reports.onCatalog?(catalog)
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
