import CoreGraphics
import Foundation
import PeeringKit
import os

private let largerTextLog = Logger(subsystem: "pl.dmq.peering.host", category: "larger-text")

/// Draws the streamed physical display larger while a phone watches, and puts its mode back afterwards. Changes are
/// made `.forSession`, so the system restores the display itself if the host quits or crashes mid-stream.
@MainActor
final class LargerTextWhileStreaming {
    static let defaultsKey = "largerTextWhileStreaming"

    private var changed: (display: CGDirectDisplayID, original: CGDisplayMode, level: Int)?

    /// The connected phone's own choice, which wins over the Mac's stored one while it streams.
    var sessionLevel: Int?

    /// 0 as the Mac is, 1 larger, 2 largest. The Mac's own switch is a plain on or off, and on means 1.
    var level: Int { sessionLevel ?? (UserDefaults.standard.bool(forKey: Self.defaultsKey) ? 1 : 0) }

    /// Returns true when the display's mode changed, so the caller re-reads the stream's size.
    @discardableResult
    func update(display wanted: CGDirectDisplayID?) -> Bool {
        let target = level > 0 ? wanted : nil
        guard changed?.display != target || (target != nil && changed?.level != level) else { return false }
        var didChange = restore()
        if let target, enlarge(target, level: level) { didChange = true }
        return didChange
    }

    private func enlarge(_ display: CGDirectDisplayID, level: Int) -> Bool {
        guard let current = CGDisplayCopyDisplayMode(display) else { return false }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = (CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? [])
            .filter { $0.isUsableForDesktopGUI() && $0.refreshRate == current.refreshRate }
        guard let choice = LargerTextMode.choose(current: Self.describe(current), among: modes.map(Self.describe), level: level),
              let mode = modes.first(where: { Self.describe($0) == choice }),
              apply(mode, to: display)
        else {
            largerTextLog.notice("no larger mode to switch display \(display) to")
            return false
        }
        changed = (display, current, level)
        largerTextLog.notice("display \(display) drawn at \(choice.pointWidth)x\(choice.pointHeight) points while streaming")
        return true
    }

    private func restore() -> Bool {
        guard let changed else { return false }
        self.changed = nil
        let restored = apply(changed.original, to: changed.display)
        if !restored { largerTextLog.error("display \(changed.display) could not be put back to its own mode") }
        return restored
    }

    private func apply(_ mode: CGDisplayMode, to display: CGDirectDisplayID) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        guard CGConfigureDisplayWithDisplayMode(config, display, mode, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    private static func describe(_ mode: CGDisplayMode) -> LargerTextMode.Mode {
        .init(pointWidth: mode.width, pointHeight: mode.height, pixelWidth: mode.pixelWidth, pixelHeight: mode.pixelHeight)
    }
}
