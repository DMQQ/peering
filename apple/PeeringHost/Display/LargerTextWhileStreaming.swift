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

    /// How many display modes larger than its own the screen is drawn at. The Mac's own switch is a plain on or off, and on means 1.
    var level: Int { sessionLevel ?? (UserDefaults.standard.bool(forKey: Self.defaultsKey) ? 1 : 0) }

    /// Returns true when the display's mode changed, so the caller re-reads the stream's size.
    @discardableResult
    func update(display wanted: CGDirectDisplayID?) -> Bool {
        let target = level > 0 ? wanted : nil
        if let changed, changed.display == target {
            guard changed.level != level, let target else { return false }
            // From the display's own mode, not the enlarged one, and without putting it back first: two switches would flicker the screen.
            return enlarge(target, level: level, from: changed.original)
        }
        var didChange = restore()
        if let target, enlarge(target, level: level, from: nil) { didChange = true }
        return didChange
    }

    /// How many larger modes the display has, which is how far a slider can go.
    func stepCount(of display: CGDirectDisplayID) -> Int {
        guard let base = changed?.display == display ? changed?.original : CGDisplayCopyDisplayMode(display) else { return 0 }
        return LargerTextMode.larger(than: Self.describe(base), among: usableModes(of: display, like: base).map(Self.describe)).count
    }

    private func usableModes(of display: CGDirectDisplayID, like base: CGDisplayMode) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? [])
            .filter { $0.isUsableForDesktopGUI() && $0.refreshRate == base.refreshRate }
    }

    private func enlarge(_ display: CGDirectDisplayID, level: Int, from original: CGDisplayMode?) -> Bool {
        guard let current = original ?? CGDisplayCopyDisplayMode(display) else { return false }
        let modes = usableModes(of: display, like: current)
        guard let choice = LargerTextMode.choose(current: Self.describe(current), among: modes.map(Self.describe), step: level),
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
