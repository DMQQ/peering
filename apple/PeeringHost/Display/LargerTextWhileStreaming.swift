import CoreGraphics
import Foundation
import PeeringKit
import os

private let largerTextLog = Logger(subsystem: "pl.dmq.peering.host", category: "larger-text")

/// Draws the streamed physical display larger while a phone watches, and puts its mode back afterwards. Changes are
/// made `.forSession`, which did not put the mode back when the host quit mid-stream: the display stayed enlarged, the next run read that as its own mode, and the phone's slider found one step left. So the original mode is written down and put back at the next launch.
@MainActor
final class LargerTextWhileStreaming {
    static let defaultsKey = "largerTextWhileStreaming"
    private static let pendingRestoreKey = "largerTextPendingRestore"

    init() { restoreInterruptedChange() }

    private var changed: (display: CGDirectDisplayID, original: CGDisplayMode, level: Int)?

    /// The display this is holding enlarged, if any.
    var heldDisplay: CGDirectDisplayID? { changed?.display }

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
        UserDefaults.standard.set(
            ["display": Int(display), "original": Int(current.ioDisplayModeID), "enlarged": Int(mode.ioDisplayModeID)],
            forKey: Self.pendingRestoreKey
        )
        largerTextLog.notice("display \(display) drawn at \(choice.pointWidth)x\(choice.pointHeight) points while streaming")
        return true
    }

    /// Quitting while a phone has the screen enlarged would otherwise leave it so.
    func restoreForTermination() { restore() }

    @discardableResult
    private func restore() -> Bool {
        guard let changed else { return false }
        self.changed = nil
        let restored = apply(changed.original, to: changed.display)
        if restored { UserDefaults.standard.removeObject(forKey: Self.pendingRestoreKey) }
        if !restored { largerTextLog.error("display \(changed.display) could not be put back to its own mode") }
        return restored
    }

    /// A mode this host set and never put back, because it quit while streaming. Put back only if the display is still in the mode written down, so a mode the user chose since is left alone.
    private func restoreInterruptedChange() {
        let defaults = UserDefaults.standard
        guard let saved = defaults.dictionary(forKey: Self.pendingRestoreKey) as? [String: Int],
              let display = saved["display"].map({ CGDirectDisplayID($0) }),
              let originalID = saved["original"], let enlargedID = saved["enlarged"]
        else { return }
        defaults.removeObject(forKey: Self.pendingRestoreKey)
        guard let current = CGDisplayCopyDisplayMode(display), Int(current.ioDisplayModeID) == enlargedID else { return }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
        guard let original = modes.first(where: { Int($0.ioDisplayModeID) == originalID }) else { return }
        if apply(original, to: display) {
            largerTextLog.notice("display \(display) put back to its own mode after an interrupted stream")
        } else {
            largerTextLog.error("display \(display) could not be put back after an interrupted stream")
        }
    }

    private func apply(_ mode: CGDisplayMode, to display: CGDirectDisplayID) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        guard CGConfigureDisplayWithDisplayMode(config, display, mode, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        // In the same transaction: left to the system, a mode with another size in points moved the neighbours and the arrangement stayed moved.
        for (id, origin) in Self.neighbourOrigins(whenResizing: display, to: CGSize(width: mode.width, height: mode.height)) {
            CGConfigureDisplayOrigin(config, id, Int32(origin.x.rounded()), Int32(origin.y.rounded()))
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    /// Mirrored displays share the one picture and have no place of their own to keep.
    private static func neighbourOrigins(whenResizing display: CGDirectDisplayID, to size: CGSize) -> [CGDirectDisplayID: CGPoint] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [:] }
        let others = ids.prefix(Int(count))
            .filter { $0 != display && CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
            .map { (id: $0, frame: CGDisplayBounds($0)) }
        return DisplayArrangement.origins(of: others, afterResizing: CGDisplayBounds(display), to: size)
    }

    private static func describe(_ mode: CGDisplayMode) -> LargerTextMode.Mode {
        .init(pointWidth: mode.width, pointHeight: mode.height, pixelWidth: mode.pixelWidth, pixelHeight: mode.pixelHeight)
    }
}
