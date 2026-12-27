import CoreGraphics
import Foundation

/// What the host is capturing. Stores platform-neutral raw values rather than `CGDirectDisplayID` or
/// `CGWindowID`, which live in macOS-only headers this module, compiled for iOS too, cannot name.
public enum CaptureSource: Codable, Sendable, Hashable {
    /// A whole display. `UInt32` is a `CGDirectDisplayID` raw value.
    case display(UInt32)
    /// Every window belonging to one process, composited. `Int32` is a `pid_t`.
    case application(Int32)
    /// A single window. `UInt32` is a `CGWindowID` raw value.
    case window(UInt32)

    /// Several sources drawn into one picture, at the rectangles the client asked for. It takes no input, since a tile's picture means a different coordinate per tile.
    case mosaic(MosaicLayout)

    public var stableID: String {
        switch self {
        case .display(let id): return "display:\(id)"
        case .application(let pid): return "application:\(pid)"
        case .window(let id): return "window:\(id)"
        case .mosaic(let layout):
            // The canvas size is part of the name but the frame rate is not: the same arrangement redrawn faster is the same picture.
            let name = "\(layout.canvas.width)x\(layout.canvas.height)"
                + layout.tiles.map { "|\($0.stableID)" }.joined()

            // Hashed by hand rather than with `Hasher`, which is seeded per process: a name that
            // changed on every launch would make the same arrangement a new picture every time.
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            for byte in name.utf8 {
                hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
            }
            return "mosaic:\(String(hash, radix: 16))"
        }
    }

    /// A mosaic is only asked for, never offered by the Mac, so the host refuses input while one is up.
    public var isMosaic: Bool {
        if case .mosaic = self { return true }
        return false
    }

    public var mosaicLayout: MosaicLayout? {
        if case .mosaic(let layout) = self { return layout }
        return nil
    }

    /// Whether the captured content moves unannounced; only the per-frame content rect sees an app or window being dragged or resized.
    public var contentMovesOnItsOwn: Bool {
        switch self {
        case .display: return false
        case .application, .window: return true
        // A mosaic is a display: a tile resizing must not reset where the user was looking.
        case .mosaic: return false
        }
    }
}

extension CaptureSource: WireUnion {
    public static func hasWireCase(named name: String) -> Bool { CodingKeys(stringValue: name) != nil }
}
