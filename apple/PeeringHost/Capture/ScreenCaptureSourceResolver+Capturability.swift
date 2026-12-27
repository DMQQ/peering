import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

extension ScreenCaptureSourceResolver {
    func capturability(of source: CaptureSource) async -> SourceCapturability {
        // A listing taken before a window opened would refuse it.
        switch source {
        case .application, .window: invalidateIfWindowsOpenedOrClosed()
        case .display, .mosaic: break
        }
        let wasCurrent = lock.withLock { !isStale }
        // Unreadable is unknown: the start is what names the reason, as it did before this was asked.
        guard var rows = try? await offeredDescriptors() else { return .unknown }
        // The window server shows it and the kept listing does not, so the listing is the one that is behind.
        if wasCurrent, !rows.contains(where: { $0.source == source }), Self.isOnScreenNow(source) {
            markStale()
            guard let fresh = try? await offeredDescriptors() else { return .unknown }
            rows = fresh
        }
        // No display at all is a Mac still waking, which a start waits out.
        guard rows.contains(where: { $0.kind == .display }) else { return .unknown }
        return rows.contains { $0.source == source } ? .capturable : .notCapturable
    }

    private static func isOnScreenNow(_ source: CaptureSource) -> Bool {
        switch source {
        case .application(let processID): hasOnScreenWindow(processID: processID)
        case .window(let id): isOnScreen(windowID: id)
        case .display(let id): CGDisplayIsOnline(id) != 0
        case .mosaic: false
        }
    }
}
